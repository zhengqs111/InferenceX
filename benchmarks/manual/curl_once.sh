#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Defaults for the PD proxy and the request to replay.
BASE_URL="${BASE_URL:-http://10.246.164.16:1999}"
MODEL="${MODEL:-}"  # When empty, use the request's model or query /v1/models.
INPUT="${INPUT:-$DIR/requests-dsv41-40k.jsonl}"

# Capture the first JSONL request for curl's stdin so only the response goes to stdout.
payload="$("${PYTHON:-python3}" - "$INPUT" "$MODEL" "${BASE_URL%/}" <<'PY'
import json
import os
import sys
from urllib.request import Request, urlopen

path, model, base_url = sys.argv[1:]
with open(path, encoding="utf-8-sig") as dataset:
    first_line = next((line for line in dataset if line.strip()), None)
if first_line is None:
    sys.exit(f"No request found in {path}")

request = json.loads(first_line)
if not isinstance(request, dict):
    sys.exit("The first request must be a JSON object")
if model:
    request["model"] = model
elif not request.get("model"):
    api_key = os.environ.get("OPENAI_API_KEY")
    headers = {"Authorization": f"Bearer {api_key}"} if api_key else {}
    models_url = f"{base_url}/v1/models"
    try:
        with urlopen(Request(models_url, headers=headers), timeout=10) as response:
            request["model"] = json.load(response)["data"][0]["id"]
    except (OSError, ValueError, KeyError, IndexError, TypeError) as error:
        sys.exit(f"Cannot read a model ID from {models_url}: {error}. Set MODEL in curl_once.sh.")
if not isinstance(request.get("model"), str) or not request["model"]:
    sys.exit("Set MODEL or include model in the request")
if request.get("stream_options") is not None and request.get("stream") is None:
    request["stream"] = True
print(json.dumps(request))
PY
)"

headers=(-H 'Content-Type: application/json')
if [[ -n "${OPENAI_API_KEY:-}" ]]; then
  headers+=(-H "Authorization: Bearer $OPENAI_API_KEY")
fi

printf '%s' "$payload" | curl -q -fsSN "${headers[@]}" --data-binary @- \
  "${BASE_URL%/}/v1/chat/completions"
