#!/usr/bin/env bash
# Netlify has no Flutter, so this installs it and builds the web app.
set -euo pipefail
: "${SUPABASE_URL:?Add SUPABASE_URL in Netlify > Site configuration > Environment variables}"
: "${SUPABASE_KEY:?Add SUPABASE_KEY in Netlify > Site configuration > Environment variables}"

if [ ! -d "$HOME/flutter" ]; then
  git clone https://github.com/flutter/flutter.git --depth 1 -b stable "$HOME/flutter"
fi
export PATH="$HOME/flutter/bin:$PATH"

flutter config --no-analytics || true
flutter create . --platforms=web --org in.edu.bhc
flutter pub get
flutter build web --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_KEY="$SUPABASE_KEY" \
  --dart-define=GEMINI_API_KEY="${GEMINI_API_KEY:-}"
