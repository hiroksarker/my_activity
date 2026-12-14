#!/bin/bash

# Daily Explorer Activities - PocketBase Setup Script
# This script downloads and sets up PocketBase with the required schema

set -euo pipefail

# The superuser login comes from the environment, never from this file.
# (An earlier version hard-coded admin@example.com / admin123456.)
: "${PB_ADMIN_EMAIL:?Set PB_ADMIN_EMAIL to the superuser email}"
: "${PB_ADMIN_PASSWORD:?Set PB_ADMIN_PASSWORD to a long, random password}"
if [ "${#PB_ADMIN_PASSWORD}" -lt 12 ]; then
    echo "❌ PB_ADMIN_PASSWORD must be at least 12 characters"
    exit 1
fi

echo "🚀 Setting up PocketBase for Daily Explorer Activities..."

# Create backend directory if it doesn't exist
mkdir -p backend

# Download PocketBase if not already present
if [ ! -f "backend/pocketbase" ]; then
    echo "📥 Downloading PocketBase..."
    cd backend
    
    # Detect OS and architecture
    OS=$(uname -s | tr '[:upper:]' '[:lower:]')
    ARCH=$(uname -m)
    
    case $ARCH in
        x86_64) ARCH="amd64" ;;
        arm64|aarch64) ARCH="arm64" ;;
        *) echo "❌ Unsupported architecture: $ARCH"; exit 1 ;;
    esac
    
    # The migrations in backend/pb_migrations need PocketBase 0.23 or newer.
    POCKETBASE_VERSION="${POCKETBASE_VERSION:-0.40.6}"
    RELEASE_URL="https://github.com/pocketbase/pocketbase/releases/download/v${POCKETBASE_VERSION}"
    ZIP_NAME="pocketbase_${POCKETBASE_VERSION}_${OS}_${ARCH}.zip"

    echo "📦 Downloading from: ${RELEASE_URL}/${ZIP_NAME}"
    curl -fsSL -o "$ZIP_NAME" "${RELEASE_URL}/${ZIP_NAME}"
    curl -fsSL -o checksums.txt "${RELEASE_URL}/checksums.txt"

    # Check the download against the release's published checksum.
    EXPECTED=$(grep " ${ZIP_NAME}\$" checksums.txt | awk '{print $1}')
    if command -v sha256sum > /dev/null; then
        ACTUAL=$(sha256sum "$ZIP_NAME" | awk '{print $1}')
    else
        ACTUAL=$(shasum -a 256 "$ZIP_NAME" | awk '{print $1}')
    fi
    if [ -z "$EXPECTED" ] || [ "$EXPECTED" != "$ACTUAL" ]; then
        echo "❌ Checksum mismatch for $ZIP_NAME"
        rm -f "$ZIP_NAME" checksums.txt
        exit 1
    fi

    # Extract and cleanup
    unzip -o "$ZIP_NAME" pocketbase
    rm -f "$ZIP_NAME" checksums.txt
    chmod +x pocketbase
    
    cd ..
    echo "✅ PocketBase downloaded successfully!"
else
    echo "✅ PocketBase already exists"
fi

cd backend

# Apply migrations and create (or update) the superuser before serving.
./pocketbase migrate up
./pocketbase superuser upsert "$PB_ADMIN_EMAIL" "$PB_ADMIN_PASSWORD" > /dev/null
echo "👤 Superuser ready: $PB_ADMIN_EMAIL"

# Start PocketBase in the background
echo "🔄 Starting PocketBase server..."
./pocketbase serve --http=127.0.0.1:8090 &
POCKETBASE_PID=$!

# Wait for PocketBase to start
echo "⏳ Waiting for PocketBase to start..."
sleep 5

# Check if PocketBase is running
if ! curl -s http://localhost:8090/api/health > /dev/null; then
    echo "❌ PocketBase failed to start"
    kill $POCKETBASE_PID 2>/dev/null || true
    exit 1
fi

echo "✅ PocketBase is running on http://localhost:8090"

echo "🎉 PocketBase setup complete!"
echo ""
echo "📋 Next steps:"
echo "1. Open http://localhost:8090/_/ to access the admin panel"
echo "2. Log in with PB_ADMIN_EMAIL and PB_ADMIN_PASSWORD"
echo "3. Import the schema from backend/pb_schema.json"
echo "4. Run 'flutter pub get' to install dependencies"
echo "5. Run your Flutter app!"
echo ""
echo "🔧 To stop PocketBase: kill $POCKETBASE_PID"
echo "💾 PocketBase PID saved to: backend/pocketbase.pid"

# Save PID for later cleanup
echo $POCKETBASE_PID > backend/pocketbase.pid

cd ..