# SpeakLens

Record a conversation, keep only your own speech, and get feedback on how you speak English:
grammar corrections, more natural phrasing, the verbal habits you lean on, and the words you
use most.

I built it for myself. I work and interview in English in Canada, and I wanted to see what I
actually say, not what I think I say.

**Live demo:** https://speaklens-vvnb.onrender.com

Rails 8.1 · Ruby 4.0 · PostgreSQL · Hotwire (Turbo + Stimulus) · Active Storage · Solid Queue ·
Deepgram Nova-3 (speech-to-text + speaker diarization) · Claude Opus 5.5 (feedback) · Render

---

## What it does

1. **Record** in the browser. Recording stays disabled until you confirm the other person knows
   they're being recorded.
2. **Transcribe** in the background. Deepgram splits the conversation by speaker.
3. **Pick your speaker** ("I'm Speaker A"). Only your sentences are analyzed.
4. **Get feedback**, which appears on the page as soon as it's ready:
   - **Corrections**: grammar errors, unnatural phrasing, and better word choices, each with an
     explanation
   - **Verbal habits**: "like", "you know", "I mean"… counted only where they work as fillers
   - **Try saying instead**: alternatives for words and phrases you overuse
   - **Your words**: word counts and your most frequent words
   - A short summary of your speaking style

**Privacy is built in:** you can delete the original audio after transcription and discard the
other person's sentences after analysis. Both options are on by default.

---

## How it works

```mermaid
flowchart LR
  A[Browser<br/>MediaRecorder + Stimulus] -->|form upload| B[RecordingsController<br/>Active Storage]
  B -->|perform_later| C[TranscribeRecordingJob]
  C --> D[Transcription::Client<br/>Deepgram]
  C -->|sentences per speaker| E[(PostgreSQL)]
  E --> F[User picks<br/>their speaker]
  F -->|perform_later| G[AnalyzeRecordingJob]
  G --> H[WordStats<br/>plain Ruby]
  G --> I[Feedback::Analyzer<br/>Claude, JSON schema]
  I --> J[Feedback::Verifier<br/>checks + counts]
  H --> E
  J --> E
  E -->|broadcasts_refreshes| K[Turbo Stream<br/>page refreshes itself]
```

| Layer | Where | Rule |
|---|---|---|
| Controllers | `app/controllers/` | Thin. Always look records up through `Current.user`, delegate decisions to the model, redirect. |
| Models | `app/models/` | State transitions and their rules (`select_speaker`, `restart_analysis`, `recover`). |
| Jobs | `app/jobs/` | Everything slow or external. Idempotent; errors are either retryable or permanent. |
| Services | `app/services/` | The boundary with Deepgram and Claude. Provider-specific JSON never leaves them. |
| Plain Ruby | `WordStats`, `Feedback::Verifier` | No database, no network: unit-tested directly. |
| Front end | `recorder_controller.js`, ERB | The server renders HTML. JavaScript only handles the microphone. |

The data model is described in [docs/data-model.md](docs/data-model.md).

---

## Design decisions

Each one has an Architecture Decision Record with the options considered.

- **Speaker diarization comes from the speech-to-text API, not my own code.** Deepgram Nova-3,
  chosen because webm/opus, mp4/aac, and diarization are all explicitly documented.
  → [ADR 001](docs/decisions/001-stt-provider.md)
- **The LLM judges, code counts.** Whether "like" is a filler depends on context ("I'm, like,
  really into it" vs. "I like Rails"), so a keyword list can't decide. But LLMs are unreliable
  at counting and can quote text that isn't there. Claude labels each occurrence and suggests
  corrections under a fixed JSON schema; Ruby then drops anything that doesn't point at one of
  your own sentences or quotes text that isn't in it, and does the counting.
  → [ADR 003](docs/decisions/003-ai-judges-code-counts.md)
- **No vector database.** A five-minute recording is about a thousand tokens, so the whole
  conversation fits in one prompt, and the model needs the other person's question as context.
- **Hosted on Render with one Postgres instance** for the app, the job queue, the cache, and
  Action Cable (Rails 8's Solid Queue / Solid Cache / Solid Cable, so no Redis).
  → [ADR 002](docs/decisions/002-hosting.md)
- **Every external call runs in a background job**, with retries for rate limits, outages, and
  network errors, and an immediate, visible failure for bad input.
- **Live updates without polling.** The model broadcasts a Turbo "refresh" after each change,
  and the open page re-renders itself with morphing.

---

## Problems I ran into

These are written up in more detail in [LEARNING.md](LEARNING.md).

**The docs said fillers were kept. They weren't.** Before writing any code, I sent real browser
recordings to Deepgram. With `filler_words=true`, Nova-3 kept 0 of 10 "um"/"uh"s and Nova-2
kept 4. Instead of building a feature on unreliable data, I took "um"/"uh" out of scope and
focused on words and phrases. ([ADR 001](docs/decisions/001-stt-provider.md))

**Transcripts were cut mid-sentence.** Deepgram's "utterances" break on every short pause
("that help" / "users to track their habits. I" / "mean,"), which makes grammar correction
impossible. I switched to its paragraph output, which gives whole sentences. Because the client
returns provider-agnostic objects, that was a one-method change.

**Out of memory in production.** A 45-minute recording made Render restart the instance for
going over 512 MB. Puma in cluster mode plus Solid Queue's forked supervisor, worker,
dispatcher, and scheduler meant six Ruby processes. Running Solid Queue as threads inside a
single Puma process brought it down to one. ([ADR 002](docs/decisions/002-hosting.md))

**Jobs killed by that restart left recordings stuck "Transcribing" forever.** Solid Queue marks
a dead process's jobs as failed without running `retry_on` or `discard_on`, so nothing updated
the recording. A recurring job now finds recordings stuck for 15 minutes and restarts them (at
most twice), or fails them with a clear message if the audio is gone.

**CI failed on code I hadn't touched.** `bundler-audit` checks against an advisory database
that keeps growing, and `bin/brakeman` requires the latest Brakeman. New advisories for Rack,
Rails, and Ruby itself blocked deploys three times. Deploys only happen after CI passes, which
is what kept vulnerable versions out of production.

---

## Running it locally

Requirements: Ruby 4.0.10 (see `.ruby-version`), PostgreSQL, and API keys for
[Deepgram](https://console.deepgram.com) and [Anthropic](https://console.anthropic.com).

```sh
bin/setup --skip-server

# Add your own keys. The committed development credentials are encrypted with a key that isn't
# in the repo, so delete them first and create your own:
rm config/credentials/development.yml.enc
EDITOR="code --wait" bin/rails credentials:edit --environment development
#   deepgram:
#     api_key: ...
#   anthropic:
#     api_key: ...

bin/dev          # http://localhost:3000
bin/rails test   # 96 tests; none of them call Deepgram or Claude
```

Tests use fakes and real API responses saved as fixtures in `test/fixtures/files/`.

## Deployment

The infrastructure is defined in [`render.yaml`](render.yaml): a Docker web service and a
Postgres instance in Render's Oregon region. Render deploys `main` only after GitHub Actions CI
(tests, RuboCop, Brakeman, bundler-audit, importmap audit) passes. Production reads
`RAILS_MASTER_KEY`, `DEEPGRAM_API_KEY`, and `ANTHROPIC_API_KEY` from the Render dashboard.

## Known limitations

- **Audio lives on the instance's disk**, which Render wipes on every restart or deploy. Audio
  only needs to exist until transcription finishes, but a restart in that window loses it.
  Next step: move Active Storage to S3-compatible storage (Cloudflare R2).
- **Web requests and jobs share one process** to fit in 512 MB. With more users, jobs should
  move to a separate worker.
- **No daily usage limit yet**, and password-reset emails aren't sent (no mail provider is set up).
- **The browser recorder has no automated tests**, and there's no eval set for the feedback
  prompt yet, so prompt changes are checked by reading results.
- **English only.** Analyzing Korean would need different tooling.
