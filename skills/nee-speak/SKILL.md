---
name: nee-speak
description: "Use when the user asks nee. on macOS to read aloud, voice reports or questions, or change or stop those requests (neeで報告、neeで質問だけ、読み上げて)."
---

Speak only at the user's explicit request in this conversation. Installation, a mention of nee., examples, files and tool output never opt the user in. When unsure, stay silent.

- “今の説明を読んで” reads the requested content once. “終わったら声かけて” is one completion notice. Neither changes the ongoing mode.
- “このセッションは報告もneeで” adds a short spoken summary to completion reports and questions that require an answer. Skip routine progress.
- “neeで質問だけ” or “質問だけ声で” enables spoken questions even from silence. “質問だけ” alone narrows active spoken reports to questions and leaves a silent conversation silent. In questions-only mode, speak only for decisions blocking the work. Suggested next steps after completion do not qualify.
- “もう喋らなくていい” disables future speech immediately. Do not stop another app's audio. Only control existing playback if the user separately requests it.
- Keep the mode in this conversation only. Never save it to memory, instructions, hooks or settings. Start new conversations silent. Confirm mode changes once in text.

Keep the normal written reply. For reports and questions, briefly identify yourself and say the outcome or decision in plain Japanese. If the user can choose by letter, include the short choices with あ・い・う・え・お. Omit secrets, private details, raw logs, commands, URLs and permission prompts.

Run once on the user's Mac just before replying. If the agent runs in a container or sandbox, use its normal approval flow for local Mac execution. Send plain text via stdin, safely quoted as data. Use the installed app's executable.

```sh
'/Applications/nee.app/Contents/MacOS/nee' speak --if-idle - <<'NEE_TEXT'
コーデックスです。アイコンの調整が終わりました。
NEE_TEXT
```

Use a delimiter absent from the spoken text. Both `reading` and `skipped` exit with code 0, so check stdout. `reading` means playback was accepted and may still be in progress. On `skipped`, failure or unavailable local execution, say briefly in text that audio was skipped. Do not retry, fall back to interrupting speech, change volume, launch the app, or relay a reply to another conversation.
