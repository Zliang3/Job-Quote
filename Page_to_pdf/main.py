#!/usr/bin/env python3
"""
main.py - Image-to-PDF "document" converter.

Converts all supported images in a directory into a structured PDF document,
placing each image on a standard page (Letter/A4) with consistent margins,
centered, and scaled to fit while preserving aspect ratio. Optionally adds a
simple header (filename) and footer (page number) to each page.

Two output modes:
    --combined   All images become pages of ONE output PDF (default).
    --separate   One PDF is produced per image, plus a manifest.json that
                 records the mapping between source images and output PDFs.

By default, each page embeds the original image (scaled/centered). Pass
--ocr to instead extract the image's text via Tesseract OCR and lay it out
as a clean, reflowed text document (normal wrapping paragraphs, one
consistent font) instead of embedding the picture. Headings/larger source
text are rendered at a proportionally larger size than body text, based on
their real OCR-measured height, so the document keeps some of the
original's visual hierarchy without fabricating formatting that isn't
actually recoverable from a photo (Tesseract exposes no bold/italic/font
data at all -- only text and pixel position).

Supported input formats: .jpg, .jpeg, .png, .webp, .bmp, .tiff, .tif

--------------------------------------------------------------------------
CLI usage examples
--------------------------------------------------------------------------
    # Combined PDF (default), Letter size, with header/footer:
    python main.py ./photos

    # Combined PDF, explicit output file, A4 page size:
    python main.py ./photos --combined -o ./photos/album.pdf --page-size a4

    # One PDF per image, written to a custom output directory:
    python main.py ./photos --separate -o ./photos/pdf_out

    # Wider margins, no header/footer:
    python main.py ./photos --margin 1.0 --no-header

    # OCR mode: extract text as a clean reflowed document instead of the image:
    python main.py ./photos --ocr

--------------------------------------------------------------------------
Dependencies (see requirements.txt): Pillow, reportlab
--ocr mode additionally requires: pytesseract (pip) + the Tesseract binary
    (e.g. `brew install tesseract` on macOS, `apt install tesseract-ocr`
    on Debian/Ubuntu).
--------------------------------------------------------------------------
"""

import argparse
import functools
import json
import logging
import os
import re
import statistics
import sys
from datetime import datetime
from xml.sax.saxutils import escape as xml_escape

from PIL import Image, UnidentifiedImageError
from reportlab.lib import colors
from reportlab.lib.pagesizes import letter, A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import inch
from reportlab.pdfgen import canvas
from reportlab.lib.utils import ImageReader
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, PageBreak

# --------------------------------------------------------------------------
# Constants
# --------------------------------------------------------------------------

SUPPORTED_EXTS = {".jpg", ".jpeg", ".png", ".webp", ".bmp", ".tiff", ".tif"}
PAGE_SIZES = {"letter": letter, "a4": A4}

HEADER_HEIGHT = 0.35 * inch   # vertical space reserved for the header band
FOOTER_HEIGHT = 0.30 * inch   # vertical space reserved for the footer band

logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")
log = logging.getLogger("img2pdf")


# --------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------

def natural_sort_key(name):
    """
    Split a filename into a list of string/int chunks so that sorting is
    'natural' -- e.g. 'img2.png' sorts before 'img10.png' instead of after
    (which is what a plain lexicographic sort would do, since '1' < '2').
    """
    parts = re.split(r"(\d+)", name)
    return [int(p) if p.isdigit() else p.lower() for p in parts]


def discover_images(input_dir):
    """
    Return a naturally-sorted list of absolute paths to supported image
    files directly inside input_dir (non-recursive).
    """
    try:
        entries = os.listdir(input_dir)
    except OSError as e:
        log.error("Cannot read directory '%s': %s", input_dir, e)
        sys.exit(1)

    files = [
        f for f in entries
        if os.path.isfile(os.path.join(input_dir, f))
        and os.path.splitext(f)[1].lower() in SUPPORTED_EXTS
    ]
    files.sort(key=natural_sort_key)
    return [os.path.join(input_dir, f) for f in files]


def validate_image(path):
    """
    Quickly check that a file is a readable, non-corrupt image without
    keeping it open. Returns (True, None) if valid, or (False, reason) if
    the file should be skipped.

    Uses Image.verify(), which detects most corruption/truncation issues.
    Note: after verify() the file handle is unusable, so callers must
    re-open the image separately to actually process it.
    """
    try:
        with Image.open(path) as img:
            img.verify()
        return True, None
    except (UnidentifiedImageError, OSError, ValueError, SyntaxError) as e:
        return False, str(e)


def prepare_image_for_pdf(img):
    """
    Normalize a PIL image to RGB so it can be safely embedded in a PDF.

    - Images with an alpha channel (RGBA/LA, or palette images with a
      transparency entry) are flattened onto a white background so
      transparent areas don't render as black in the PDF.
    - Anything else is simply converted to RGB (e.g. CMYK, grayscale, P).
    """
    if img.mode in ("RGBA", "LA") or (img.mode == "P" and "transparency" in img.info):
        rgba = img.convert("RGBA")
        background = Image.new("RGB", rgba.size, (255, 255, 255))
        background.paste(rgba, mask=rgba.split()[-1])  # use alpha as mask
        return background
    if img.mode != "RGB":
        return img.convert("RGB")
    return img


def draw_header_footer(c, filename, page_num, total_pages, page_w, page_h, margin):
    """Draw a simple header (filename + date) and footer (page number)."""
    c.saveState()
    c.setFont("Helvetica", 9)
    c.setFillGray(0.35)

    # Header: filename on the left, date on the right, with a rule beneath.
    header_baseline = page_h - margin - 0.15 * inch
    c.drawString(margin, header_baseline, truncate_text(c, filename, page_w - 2 * margin - 1.2 * inch))
    c.drawRightString(page_w - margin, header_baseline, datetime.now().strftime("%Y-%m-%d"))
    c.setStrokeGray(0.7)
    c.line(margin, header_baseline - 6, page_w - margin, header_baseline - 6)

    # Footer: centered "Page X of Y", with a rule above.
    footer_baseline = margin - 0.05 * inch
    c.line(margin, footer_baseline + 12, page_w - margin, footer_baseline + 12)
    c.drawCentredString(page_w / 2.0, footer_baseline, f"Page {page_num} of {total_pages}")

    c.restoreState()


def truncate_text(c, text, max_width, font="Helvetica", size=9):
    """Truncate text with an ellipsis so it fits within max_width points."""
    if c.stringWidth(text, font, size) <= max_width:
        return text
    ellipsis = "..."
    while text and c.stringWidth(text + ellipsis, font, size) > max_width:
        text = text[:-1]
    return text + ellipsis if text else ellipsis


def compute_placement(img_w_px, img_h_px, page_w, page_h, margin, show_header):
    """
    Compute the (x, y, draw_w, draw_h) rectangle -- in PDF points -- at
    which an image of pixel size (img_w_px, img_h_px) should be drawn so
    that it is centered within the page's content area and scaled to fit
    while preserving its aspect ratio.
    """
    header_space = HEADER_HEIGHT if show_header else 0
    footer_space = FOOTER_HEIGHT if show_header else 0

    content_w = page_w - 2 * margin
    content_h = page_h - 2 * margin - header_space - footer_space
    content_bottom = margin + footer_space

    scale = min(content_w / img_w_px, content_h / img_h_px)
    draw_w = img_w_px * scale
    draw_h = img_h_px * scale

    x = margin + (content_w - draw_w) / 2.0
    y = content_bottom + (content_h - draw_h) / 2.0
    return x, y, draw_w, draw_h


def draw_image_page(c, path, page_w, page_h, margin, show_header, page_num, total_pages):
    """
    Open one image, place it centered/scaled on a new PDF page drawn with
    canvas c, and optionally add a header/footer. Raises on failure so the
    caller can log and skip it.
    """
    with Image.open(path) as raw_img:
        img = prepare_image_for_pdf(raw_img)
        x, y, draw_w, draw_h = compute_placement(img.width, img.height, page_w, page_h, margin, show_header)
        c.drawImage(ImageReader(img), x, y, width=draw_w, height=draw_h, preserveAspectRatio=True)

    if show_header:
        draw_header_footer(c, os.path.basename(path), page_num, total_pages, page_w, page_h, margin)

    c.showPage()


# --------------------------------------------------------------------------
# OCR mode: extract text and lay it out as a reflowed document
# --------------------------------------------------------------------------

OCR_MIN_CONFIDENCE = 60   # see note in extract_document_paragraphs()
OCR_BODY_FONT_SIZE = 10.5
OCR_MIN_FONT_SIZE = 8
OCR_MAX_FONT_SIZE = 18
OCR_SIZE_SHRINKAGE_K = 4  # see note on shrinkage in extract_document_paragraphs()


def _import_pytesseract():
    try:
        import pytesseract
        from pytesseract import Output
        return pytesseract, Output
    except ImportError as e:
        raise RuntimeError(
            "OCR mode requires 'pytesseract' (pip install pytesseract) and the "
            "Tesseract binary (e.g. 'brew install tesseract' on macOS)."
        ) from e


def extract_document_paragraphs(path):
    """
    OCR one image and return its text as a list of (markup_text, font_size)
    tuples, one per paragraph, in Tesseract's reading order.

    Design notes:
    - Grouped by Tesseract's (block, paragraph) key rather than by line: on
      skewed/perspective-distorted photos (e.g. a curved page in a binder,
      shot at an angle -- as opposed to a flat scan), exact line boundaries
      are unreliable, but paragraph-level grouping is more robust, and for
      a *reflowed* document we want a paragraph's lines rejoined into
      wrapping prose anyway.
    - font_size scales with that paragraph's median OCR-detected word
      height relative to the document's overall median word height, so
      headings/larger source text render bigger than body text -- a
      truthful signal already present in the OCR data. Tesseract exposes
      no bold/italic/font-family information at all, so that's the extent
      of formatting fidelity that's honestly achievable here. Short
      paragraphs (few words) have their height estimate shrunk toward the
      document median rather than trusted outright -- on a skewed/angled
      photo, perspective distortion alone can make a couple of words look
      much taller than they really are, and a 1-2 word sample is too small
      to tell a genuine heading from that kind of noise.
    - Low-confidence detections are dropped: on angled/skewed photos, real
      words cluster around 80-99% confidence while misreads/noise scatter
      below ~60%, so that cutoff removes most garbage without losing text.
    """
    pytesseract, Output = _import_pytesseract()

    with Image.open(path) as raw_img:
        img = prepare_image_for_pdf(raw_img)
        data = pytesseract.image_to_data(img, output_type=Output.DICT)

    words = []       # flat, reading-order list of surviving words
    para_order = []  # (block_num, par_num) keys in first-seen (reading) order
    para_words = {}  # (block_num, par_num) -> list of word dicts

    for i in range(len(data["text"])):
        text = data["text"][i].strip()
        conf = float(data["conf"][i]) if str(data["conf"][i]) not in ("", "-1") else -1
        if not text or conf < OCR_MIN_CONFIDENCE:
            continue

        word = {"text": text, "height": data["height"][i]}
        words.append(word)

        key = (data["block_num"][i], data["par_num"][i])
        if key not in para_words:
            para_words[key] = []
            para_order.append(key)
        para_words[key].append(word)

    if not words:
        return []

    doc_median_height = statistics.median(w["height"] for w in words)

    paragraphs = []
    for key in para_order:
        p_words = para_words[key]
        n = len(p_words)
        para_median_height = statistics.median(w["height"] for w in p_words)

        # Shrinkage estimator: blend the paragraph's own median height with
        # the document median, weighted by how many words back it up. A
        # 20-word paragraph's median is trustworthy as-is; a 1-word
        # "paragraph" is mostly noise and shrinks close to the doc median.
        k = OCR_SIZE_SHRINKAGE_K
        smoothed_height = (n * para_median_height + k * doc_median_height) / (n + k)

        scale = (smoothed_height / doc_median_height) if doc_median_height else 1.0
        font_size = max(OCR_MIN_FONT_SIZE, min(OCR_MAX_FONT_SIZE, OCR_BODY_FONT_SIZE * scale))

        markup = " ".join(xml_escape(w["text"]) for w in p_words)
        paragraphs.append((markup, font_size))

    return paragraphs


class _NumberedCanvas(canvas.Canvas):
    """
    A reportlab Canvas that defers drawing headers/footers until save(),
    once the true total page count is known -- needed for a "Page X of Y"
    footer on a Platypus-flowed document, where the page count can't be
    known in advance the way it can for the one-image-per-page embed mode.
    This is a standard reportlab recipe.
    """

    def __init__(self, *args, header_footer_fn=None, **kwargs):
        canvas.Canvas.__init__(self, *args, **kwargs)
        self._saved_page_states = []
        self._header_footer_fn = header_footer_fn

    def showPage(self):
        self._saved_page_states.append(dict(self.__dict__))
        self._startPage()

    def save(self):
        total_pages = len(self._saved_page_states)
        for state in self._saved_page_states:
            self.__dict__.update(state)
            if self._header_footer_fn:
                self._header_footer_fn(self, self._pageNumber, total_pages)
            canvas.Canvas.showPage(self)
        canvas.Canvas.save(self)


def ocr_paragraph_styles():
    """Base ParagraphStyle for OCR body text and the per-image heading."""
    body = ParagraphStyle("OCRBody", fontName="Helvetica", fontSize=OCR_BODY_FONT_SIZE,
                           leading=OCR_BODY_FONT_SIZE * 1.35, spaceAfter=6)
    heading = ParagraphStyle("OCRHeading", fontName="Helvetica-Bold", fontSize=13,
                              leading=16, spaceBefore=4, spaceAfter=10,
                              textColor=colors.HexColor("#333333"))
    return body, heading


def build_ocr_story(path, body_style, heading_style, section_heading=None):
    """
    Build the list of Platypus flowables for one image's OCR'd text: an
    optional section heading (used in --combined mode to mark where each
    source image's text begins) followed by one Paragraph per detected
    paragraph, each at its own size-scaled ParagraphStyle.
    """
    flowables = []
    if section_heading:
        flowables.append(Paragraph(xml_escape(section_heading), heading_style))

    paragraphs = extract_document_paragraphs(path)
    if not paragraphs:
        flowables.append(Paragraph("<i>[No text detected]</i>", body_style))
        return flowables, 0

    for markup, font_size in paragraphs:
        style = body_style
        if font_size != body_style.fontSize:
            style = ParagraphStyle(f"OCRBody_{font_size:.1f}", parent=body_style,
                                    fontSize=font_size, leading=font_size * 1.35)
        flowables.append(Paragraph(markup, style))
        flowables.append(Spacer(1, 4))

    return flowables, len(paragraphs)


def build_ocr_doc(output_path, page_w, page_h, margin, show_header, story, header_label):
    """Render a Platypus story to output_path with an optional Page X of Y header/footer."""
    header_space = HEADER_HEIGHT if show_header else 0
    footer_space = FOOTER_HEIGHT if show_header else 0
    doc = SimpleDocTemplate(
        output_path, pagesize=(page_w, page_h),
        leftMargin=margin, rightMargin=margin,
        topMargin=margin + header_space, bottomMargin=margin + footer_space,
    )

    header_fn = None
    if show_header:
        def header_fn(cv, page_num, total_pages, _label=header_label):
            draw_header_footer(cv, _label, page_num, total_pages, page_w, page_h, margin)

    doc.build(story, canvasmaker=functools.partial(_NumberedCanvas, header_footer_fn=header_fn))


# --------------------------------------------------------------------------
# Modes
# --------------------------------------------------------------------------

def run_combined(valid_paths, page_w, page_h, margin, show_header, output_path):
    """Render all valid images as pages of a single combined PDF."""
    total_pages = len(valid_paths)
    c = canvas.Canvas(output_path, pagesize=(page_w, page_h))

    processed, skipped = [], []
    for i, path in enumerate(valid_paths, start=1):
        try:
            draw_image_page(c, path, page_w, page_h, margin, show_header, i, total_pages)
            processed.append(path)
        except Exception as e:
            log.warning("Skipping '%s' while rendering (%s)", os.path.basename(path), e)
            skipped.append((path, str(e)))

    c.save()
    return processed, skipped


def run_separate(valid_paths, page_w, page_h, margin, show_header, output_dir):
    """Render each valid image as its own single-page PDF, plus a manifest."""
    os.makedirs(output_dir, exist_ok=True)

    processed, skipped = [], []
    manifest = []

    for i, path in enumerate(valid_paths, start=1):
        base = os.path.splitext(os.path.basename(path))[0]
        out_pdf = os.path.join(output_dir, f"{base}.pdf")
        try:
            c = canvas.Canvas(out_pdf, pagesize=(page_w, page_h))
            draw_image_page(c, path, page_w, page_h, margin, show_header, 1, 1)
            c.save()
            processed.append(path)
            manifest.append({
                "order": i,
                "source_image": os.path.basename(path),
                "output_pdf": os.path.basename(out_pdf),
                "status": "ok",
            })
        except Exception as e:
            log.warning("Skipping '%s' while rendering (%s)", os.path.basename(path), e)
            skipped.append((path, str(e)))
            manifest.append({
                "order": i,
                "source_image": os.path.basename(path),
                "output_pdf": None,
                "status": "skipped",
                "reason": str(e),
            })

    manifest_path = os.path.join(output_dir, "manifest.json")
    with open(manifest_path, "w") as f:
        json.dump(manifest, f, indent=2)

    return processed, skipped, manifest_path


def run_ocr_combined(valid_paths, page_w, page_h, margin, show_header, output_path):
    """OCR all valid images and lay out their text as one reflowed PDF."""
    body_style, heading_style = ocr_paragraph_styles()

    processed, skipped = [], []
    story = []
    for i, path in enumerate(valid_paths, start=1):
        try:
            section, _ = build_ocr_story(path, body_style, heading_style,
                                          section_heading=os.path.basename(path))
        except Exception as e:
            log.warning("Skipping '%s' while running OCR (%s)", os.path.basename(path), e)
            skipped.append((path, str(e)))
            continue

        if processed:
            story.append(PageBreak())
        story.extend(section)
        processed.append(path)

    if story:
        build_ocr_doc(output_path, page_w, page_h, margin, show_header, story,
                       header_label="OCR Text Extract")
    return processed, skipped


def run_ocr_separate(valid_paths, page_w, page_h, margin, show_header, output_dir):
    """OCR each valid image into its own reflowed single-document PDF, plus a manifest."""
    os.makedirs(output_dir, exist_ok=True)
    body_style, heading_style = ocr_paragraph_styles()

    processed, skipped = [], []
    manifest = []

    for i, path in enumerate(valid_paths, start=1):
        base = os.path.splitext(os.path.basename(path))[0]
        out_pdf = os.path.join(output_dir, f"{base}.pdf")
        try:
            story, _ = build_ocr_story(path, body_style, heading_style)
            build_ocr_doc(out_pdf, page_w, page_h, margin, show_header, story,
                          header_label=os.path.basename(path))
            processed.append(path)
            manifest.append({
                "order": i,
                "source_image": os.path.basename(path),
                "output_pdf": os.path.basename(out_pdf),
                "status": "ok",
            })
        except Exception as e:
            log.warning("Skipping '%s' while running OCR (%s)", os.path.basename(path), e)
            skipped.append((path, str(e)))
            manifest.append({
                "order": i,
                "source_image": os.path.basename(path),
                "output_pdf": None,
                "status": "skipped",
                "reason": str(e),
            })

    manifest_path = os.path.join(output_dir, "manifest.json")
    with open(manifest_path, "w") as f:
        json.dump(manifest, f, indent=2)

    return processed, skipped, manifest_path


# --------------------------------------------------------------------------
# CLI / main
# --------------------------------------------------------------------------

def parse_args():
    parser = argparse.ArgumentParser(
        description="Convert all images in a directory into a structured PDF document.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__,
    )
    parser.add_argument("input_dir", nargs="?", default="imgs",
                         help="Directory containing image files to convert (default: 'imgs').")

    mode_group = parser.add_mutually_exclusive_group()
    mode_group.add_argument("--combined", action="store_true",
                             help="All images become pages of one output PDF (default).")
    mode_group.add_argument("--separate", action="store_true",
                             help="Produce one PDF per image, plus a manifest.json.")

    parser.add_argument("-o", "--output",
                         help="Output PDF file (--combined) or output directory (--separate). "
                              "Defaults to 'output.pdf' or 'pdf_output/' inside input_dir.")
    parser.add_argument("--page-size", choices=sorted(PAGE_SIZES.keys()), default="letter",
                         help="Page size for every output page (default: letter).")
    parser.add_argument("--margin", type=float, default=0.5,
                         help="Page margin in inches on all sides (default: 0.5).")
    parser.add_argument("--no-header", action="store_true",
                         help="Disable the filename/date header and page-number footer.")
    parser.add_argument("--ocr", action="store_true",
                         help="Extract text via OCR and lay it out as a clean reflowed text "
                              "document instead of embedding the image itself. Requires "
                              "pytesseract + the Tesseract binary.")

    return parser.parse_args()


def main():
    args = parse_args()

    input_dir = args.input_dir
    if not os.path.isdir(input_dir):
        log.error("Input directory does not exist: %s", input_dir)
        sys.exit(1)

    separate_mode = args.separate  # combined is the default when neither flag is given
    page_w, page_h = PAGE_SIZES[args.page_size]
    margin = args.margin * inch
    show_header = not args.no_header

    # --- Discover candidate files ---
    all_files = discover_images(input_dir)
    if not all_files:
        log.warning("No supported image files found in '%s' (looked for: %s)",
                     input_dir, ", ".join(sorted(SUPPORTED_EXTS)))
        print("\nSummary: 0 processed, 0 skipped. Nothing to do.")
        sys.exit(0)

    # --- Pass 1: validate every file up front (so page counts are known,
    #     and so a single bad file can be skipped without losing the rest) ---
    valid_paths = []
    pre_skipped = []  # (path, reason)
    for path in all_files:
        ok, reason = validate_image(path)
        if ok:
            valid_paths.append(path)
        else:
            log.warning("Skipping unreadable/corrupt file '%s': %s", os.path.basename(path), reason)
            pre_skipped.append((path, reason))

    if not valid_paths:
        log.error("No valid images left to process after validation.")
        print(f"\nSummary: 0 processed, {len(pre_skipped)} skipped. Nothing to do.")
        sys.exit(1)

    # --- Pass 2: render ---
    if separate_mode:
        output_dir = args.output or os.path.join(input_dir, "pdf_output")
        run_separate_fn = run_ocr_separate if args.ocr else run_separate
        processed, render_skipped, manifest_path = run_separate_fn(
            valid_paths, page_w, page_h, margin, show_header, output_dir
        )
        output_desc = f"{output_dir}  (manifest: {manifest_path})"
    else:
        output_path = args.output or os.path.join(input_dir, "output.pdf")
        run_combined_fn = run_ocr_combined if args.ocr else run_combined
        processed, render_skipped = run_combined_fn(
            valid_paths, page_w, page_h, margin, show_header, output_path
        )
        output_desc = output_path

    all_skipped = pre_skipped + render_skipped

    # --- Summary ---
    print("\n----- Summary -----")
    mode_desc = "separate" if separate_mode else "combined"
    if args.ocr:
        mode_desc += " + ocr"
    print(f"Mode:      {mode_desc}")
    print(f"Found:     {len(all_files)} image file(s)")
    print(f"Processed: {len(processed)}")
    print(f"Skipped:   {len(all_skipped)}")
    if all_skipped:
        for path, reason in all_skipped:
            print(f"  - {os.path.basename(path)}: {reason}")
    print(f"Output:    {output_desc}")
    print("--------------------")


if __name__ == "__main__":
    main()
