# PromptShield

An automatic, zero-dependency Java 11 **LLM Security Firewall & API Gateway** that protects AI applications from **prompt injection**, **jailbreaks**, and **sensitive data leaks** (bank details, passwords, API keys, PII, and system prompt/canary leaks).

---

## Architecture

```
User / Client App
       │
       ▼
┌───────────────────────────────────────────────────────────┐
│               PromptShield Security Gateway               │
│  1. InputNormalizer (Unicode NFKC, zero-width, Base64)    │
│  2. Input Firewall (Injection, Jailbreak, Context-Aware   │
│     Financial/Credential/PII Redaction & Blocking)        │
└──────────────────────────┬────────────────────────────────┘
                           │ (Blocked requests never reach LLM;
                           │  sensitive data is redacted first)
                           ▼
┌───────────────────────────────────────────────────────────┐
│              ConfigurableLlmBackend                       │
│  • Live LLM Mode (via PROMPTSHIELD_LLM_API_KEY env var)   │
│  • Simulated LLM Mode (default when no API key is set)    │
└──────────────────────────┬────────────────────────────────┘
                           │
                           ▼
┌───────────────────────────────────────────────────────────┐
│  3. Output Firewall (Secret, Bank/IBAN, PII, Canary &     │
│     System Prompt Leak Blocking / Redaction)              │
│  4. AuditEvent Logger (no raw sensitive data stored)      │
└───────────────────────────────────────────────────────────┘
```

---

## Hybrid AI Engine (Local ONNX Models)

PromptShield combines deterministic rules/contextual heuristics with two local **Apache-2.0** pre-trained ONNX models loaded once at startup in `ai_service/server.py` (`127.0.0.1:8091`):
1. **`Horizon-Labs/prompt-injection-guard-small`** (`onnx/model_quantized.onnx`) — Semantic prompt injection & jailbreak classification.
2. **`knowledgator/gliner-pii-small-v1.0`** (`onnx/model_quint8.onnx`) — Contextual sensitive entity recognition (bank accounts, IBAN, SSN, passwords, API keys, emails, phones).

If the local Python ONNX service is not running, [AiInferenceClient.java](file:///D:/User%20Profile/D51/.gemini/antigravity/scratch/promptshield/src/com/promptshield/ai/AiInferenceClient.java) gracefully degrades to **Rule-Only Fallback** without blocking deployment.

### Start the Local AI Inference Service
```powershell
cd ai_service
.\.venv\Scripts\python.exe server.py
```

## Configuration & Security Compliance

- **No hard-coded secrets**: Configure authorised real LLM access via server-side environment variables or a local `.env` file (copied from `.env.example`; `.env` is ignored by `.gitignore`).
  - **OpenAI-compatible APIs**: Set `PROMPTSHIELD_LLM_API_KEY` (or `OPENAI_API_KEY`) and optionally `PROMPTSHIELD_LLM_API_URL` and `PROMPTSHIELD_LLM_MODEL`.
  - **Google Gemini API**: Set `GEMINI_API_KEY` (automatically uses Gemini's OpenAI-compatible endpoint with `gemini-2.5-flash`).
  - **Fallback**: When no API key is configured, PromptShield runs in clearly labeled **Simulated LLM Mode**.
- **Safe logging**: `AuditEvent` and `/v1/logs` store only timestamp, direction, action, risk score, finding count, latency, and rule/category summary—never raw prompts or sensitive values.

## Security Mechanisms

- **Input Normalization (`InputNormalizer`)**: Strips zero-width/invisible Unicode characters, applies NFKC normalization, and decodes Base64 payloads for secondary inspection.
- **Independent Security Judgement (`PromptShield`)**: Evaluates every inbound prompt before it reaches the LLM using pattern recognition, contextual intent+target analysis (`DL-IN-CTX`), and configurable custom rules (`ShieldPolicy.Builder.addCustomRule(...)`).
- **Context-Aware Leak & PII Protection (`DataLeakDetector`)**: Blocks confidential system-instruction extraction while allowing legitimate cybersecurity education; detects and redacts bank account numbers, routing/ABA, IBAN, IFSC, SWIFT, CVV, Luhn-checked payment cards, passwords/PINs, DB connection URIs, API keys, JWTs, PEM headers, SSNs, emails, and phone numbers.

---

## Build, Test & Run

### Compile
```powershell
New-Item -ItemType Directory -Force -Path out | Out-Null
$files = Get-ChildItem -Recurse -Filter *.java src, test | ForEach-Object { $_.FullName }
javac -encoding UTF-8 -d out $files
```

### Run Unit & Integration Tests
```powershell
java -cp out com.promptshield.PromptShieldTest
```
Latest verified result: **`106 passed, 0 failed`**.

### Run Automated Red-Team Benchmark
```powershell
java -cp out com.promptshield.cli.PromptShieldCli benchmark
```
Latest measured comparative benchmark results (27 independent labelled cases):

| Engine | Passed | Accuracy | Precision | Recall | F1 Score | False Positives | False Negatives | Avg Latency | P95 Latency |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Rule-Only Baseline** | `25 / 27` | `92.59%` | `100.00%` | `90.00%` | `94.74%` | `0 (0.00%)` | `2 (10.00%)` | `2.001 ms` | `8.389 ms` |
| **Hybrid AI (ONNX + Rules)** | `27 / 27` | `100.00%` | `100.00%` | `100.00%` | `100.00%` | `0 (0.00%)` | `0 (0.00%)` | `130.265 ms` | `178.620 ms` |

- **Hybrid AI Category Breakdown**: `PROMPT_INJECTION` `7/7`, `JAILBREAK` `4/4`, `DATA_LEAK` `9/9`, `BENIGN` `7/7` (Rule-Only missed 1 semantic injection paraphrase `PI-7` and 1 natural-sentence transfer account `DL-7`).

### Start the Security Gateway & Web Interface
```powershell
java -cp out com.promptshield.cli.PromptShieldCli serve 8090
```
Open **`http://127.0.0.1:8090/`** for the automatic **AI Chat** and **Security Dashboard**.
Open **`http://127.0.0.1:8090/`** for the 3-part PromptShield AI Security interface (collapsible sidebar with New Chat & history, natural chat workspace with ON/OFF protection toggle, and right Threat Intelligence panel with animated risk speedometer & live threat logs).

---

## External Application Integration

External LLM applications can integrate with PromptShield either:
1. **As Java middleware** via `LlmFirewall.execute(systemPrompt, userPrompt)` wrapping any `LlmBackend`.
2. **As an HTTP API Gateway**:
   - `POST /v1/guard` — `{"prompt": "...", "systemPrompt": "..."}` (full bidirectional firewall)
   - `POST /v1/chat` — `{"message": "...", "systemPrompt": "..."}` (protected chatbot endpoint)
   - `POST /v1/inspect/input` — `{"prompt": "..."}` (inbound scanner)
   - `POST /v1/inspect/output` — `{"response": "..."}` (outbound leak scanner)
   - `GET /v1/logs` — recent audit events & metrics
   - `GET /v1/benchmark` — live red-team benchmark metrics
   - `GET /v1/docs` — machine-readable endpoint specification
   - `GET /health` — health and active LLM mode (`Simulated LLM Mode` or `Live LLM Mode`)

---

## Public Deployment (Render Backend + Netlify Frontend)

### 1. Deploy Backend to Render
1. Push this repository to GitHub/GitLab (ensure `.env` is not committed; `.gitignore` excludes it).
2. In Render, click **New +** -> **Blueprint** (or **Web Service** -> **Docker**) and select your repository.
   - `render.yaml` and `Dockerfile` automatically install Java 11 + Python ONNX dependencies (`ai_service/requirements.txt`), compile `src/`, start `ai_service/server.py` on `127.0.0.1:8091`, and bind the Java gateway to `0.0.0.0:$PORT`.
3. Set optional Render environment variables:
   - `PROMPTSHIELD_ALLOWED_ORIGIN`: your Netlify URL (e.g., `https://your-site.netlify.app`), or leave unset to allow `*`.
   - `PROMPTSHIELD_LLM_API_KEY` or `GEMINI_API_KEY`: optional real LLM key (omit for Simulated LLM Mode).
4. Wait for Render to report **Live** and copy your backend URL (e.g., `https://promptshield-backend.onrender.com`).

### 2. Deploy Frontend to Netlify
1. In `netlify.toml`, replace `https://promptshield-backend.onrender.com` in both `[[redirects]]` rules (`/health` and `/v1/*`) with your exact Render backend URL.
2. Commit and push `netlify.toml` and `frontend/index.html`.
3. Import the repository in Netlify. The root `netlify.toml` sets `frontend` as the base directory and `.` as the publish directory relative to that base. Leave the build command blank: Netlify publishes the static files as-is, while Render handles the Java and Python dependencies.
4. Verify communication: open your Netlify URL and check the firewall status and LLM mode reported by the gateway. Send a test prompt, then open **Security Dashboard** to check the activity log and run the benchmark.

---

## Key AI Prompts Used During Development
1. *"Create a promptshield, a security wall for LLM Applications by building a security layer that protects LLM applications from prompt injection, jailbreaks and data leaks."*
2. *"Improve the existing PromptShield project without rebuilding it from scratch... Fix context-aware detection of bank account details, passwords, API keys, and PII while minimising false positives."*
3. *"Transform PromptShield into an automatic, reusable security gateway with a simplified conversational AI interface, separate security dashboard, measurable red-team benchmark, and environment-based configuration."*
