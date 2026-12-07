#!/usr/bin/env bash
set -euo pipefail

# Start local Python ONNX inference service in background (port 8091).
# PromptShield Java gateway starts immediately and falls back to Rule-Only mode
# until the ONNX models finish loading.
python3 /app/ai_service/server.py &

# Start Java PromptShield gateway bound to 0.0.0.0:$PORT (Render sets PORT dynamically)
exec java -cp /app/out com.promptshield.cli.PromptShieldCli serve
