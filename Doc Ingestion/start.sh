#!/bin/bash
set -e

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
BACKEND_DIR="$PROJECT_DIR/backend"

# Check for .env
if [ ! -f "$PROJECT_DIR/.env" ]; then
  if [ -f "$PROJECT_DIR/.env.example" ]; then
    cp "$PROJECT_DIR/.env.example" "$PROJECT_DIR/.env"
    echo "⚠️  Created .env from .env.example — add your ANTHROPIC_API_KEY before starting."
    exit 1
  fi
fi

# Install dependencies if venv doesn't exist
if [ ! -d "$PROJECT_DIR/.venv" ]; then
  echo "Setting up virtual environment..."
  python3 -m venv "$PROJECT_DIR/.venv"
  source "$PROJECT_DIR/.venv/bin/activate"
  pip install -q --upgrade pip
  pip install -q -r "$BACKEND_DIR/requirements.txt"
else
  source "$PROJECT_DIR/.venv/bin/activate"
fi

echo ""
echo "  Doc Intelligence Platform"
echo "  ──────────────────────────"
echo "  http://localhost:8000"
echo ""

cd "$BACKEND_DIR"
uvicorn main:app --host 0.0.0.0 --port 8000 --reload
