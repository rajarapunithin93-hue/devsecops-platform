
#!/usr/bin/env bash
set -Eeuo pipefail

TARGET="${1:?Usage: $0 <target-dir> <output-dir>}"
OUT="${2:?Usage: $0 <target-dir> <output-dir>}"

PROJECT="${PROJECT_NAME:-devsecops-project}"
DATA_DIR="${DEPENDENCY_CHECK_DATA_DIR:-$HOME/.dependency-check-data}"
DC_IMAGE="owasp/dependency-check:latest"

mkdir -p "$OUT" "$DATA_DIR"

TARGET="$(cd "$TARGET" && pwd)"
OUT="$(cd "$OUT" && pwd)"
DATA_DIR="$(cd "$DATA_DIR" && pwd)"

REPORT="$OUT/dependency-check-report.json"
LOG="$OUT/dependency-check.log"

rm -f "$REPORT" "$LOG"

EXTRA=()
if [[ -n "${NVD_API_KEY:-}" ]]; then
    EXTRA+=(--nvdApiKey "$NVD_API_KEY")
else
    echo "::warning::NVD_API_KEY is not configured."
fi

echo "Starting OWASP Dependency-Check..."

if ! command -v docker >/dev/null 2>&1; then
    echo "::error::Docker is unavailable."
    exit 1
fi

echo "Pulling Dependency-Check Docker image..."
docker pull "$DC_IMAGE"

echo "Checking Docker user permissions..."
echo "Host UID: $(id -u)"
echo "Host GID: $(id -g)"

echo "Starting Dependency-Check scan (45-minute timeout)..."

timeout --signal=TERM --kill-after=2m 45m docker run --rm \
    -e "user=$(id -un)" \
    -u "$(id -u):$(id -g)" \
    -v "$TARGET:/src" \
    -v "$OUT:/report" \
    -v "$DATA_DIR:/usr/share/dependency-check/data" \
    "$DC_IMAGE" \
    --project "$PROJECT" \
    --scan /src \
    --format JSON \
    --out /report \
    --log /report/dependency-check.log \
    "${EXTRA[@]}"

echo "Checking generated report..."

if [[ ! -s "$REPORT" ]]; then
    echo "::error::Dependency-Check report missing or empty."
    exit 1
fi

python3 -m json.tool "$REPORT" >/dev/null

echo "Dependency-Check report successfully generated."
ls -lh "$REPORT" "$LOG"
