# Third-Party Notices

## AI tool marks

The Codex, Claude and Gemini marks in `Assets/AgentMarks` come from
[CodexBar](https://github.com/steipete/CodexBar) via ato?. The Grok mark
was redrawn for ato? from a user-provided reference to the Grok Bot icon.
The names and marks belong to their respective owners. No affiliation or
endorsement is implied.

MIT License

Copyright (c) 2026 Peter Steinberger

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## Sparkle

Source: <https://github.com/sparkle-project/Sparkle>

Copyright (c) 2006-2013 Andy Matuschak.
Copyright (c) 2009-2013 Elgato Systems GmbH.
Copyright (c) 2011-2014 Kornel Lesiński.
Copyright (c) 2015-2017 Mayur Pawashe.
Copyright (c) 2014 C.W. Betts.
Copyright (c) 2014 Petroules Corporation.
Copyright (c) 2014 Big Nerd Ranch.
All rights reserved.

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## CrispASR

Source: <https://github.com/CrispStrobe/CrispASR>

nee. runs an unmodified CrispASR release as its speech engine. The notices for the libraries built
into that release ship with the app, in `Contents/Resources/crispasr/THIRD_PARTY_NOTICES.txt`.

MIT License

Copyright (c) 2023-2026 The ggml authors
Copyright (c) 2020-present Silero Team (Silero timestamp postprocessing in src/core/index_echo_windows.h)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## Cohere Transcribe 2 and Nano

The app downloads the selected speech recognition model separately from cstr on
Hugging Face. Both the original Cohere models and the GGUF conversions use the
[Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0). A copy is
included in `Contents/Resources/Chibi/LICENSE`.

- Nano · [Cohere model](https://huggingface.co/CohereLabs/cohere-transcribe-2.0-nano) · [cstr GGUF](https://huggingface.co/cstr/cohere-transcribe-2.0-nano-GGUF/blob/9a191d6b52e9f34aeb69411cb801c0ec4931f857/cohere-transcribe-2-nano-q8_0.gguf)
- Standard · [Cohere model](https://huggingface.co/CohereLabs/cohere-transcribe-2.0) · [cstr GGUF](https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/blob/2965d8452a2b9f951439f66bc287ec469a4118af/cohere-transcribe-2-q8_0.gguf)

## chibi-tts, chibi-yomi and chibi-runtime

The Japanese reader includes [chibi-runtime 0.2.0](https://www.npmjs.com/package/chibi-runtime/v/0.2.0),
[chibi-yomi and its dictionary](https://huggingface.co/simulacra-inc/chibi-yomi/tree/d76d99c3c193db5bdd3086cb1723e80fb70749fd)
and a modified [chibi-tts model](https://huggingface.co/simulacra-inc/chibi-tts/tree/f1d97065f3bd87586e2af41aef24e9acc8569c95)
from simulacra-inc. The Apache License 2.0 for these components is included in
`Contents/Resources/Chibi/LICENSE`.

- **Modified model** · hayashiii fine-tuned chibi-tts with locally generated
  [Irodori-TTS v5 Small PDD 4step](https://huggingface.co/dena-ai/Irodori-TTS-v5-Small-PDD-4step)
  samples to add the Bright voice, then applied 4-bit quantization. The
  `general.description` field in `bright-110240-q4.gguf` records these changes.
  The app displays Bright as nee, mio as nene and yamato as neo.
- **Modified JavaScript** · hayashiii bundled chibi-runtime 0.2.0 with an offline
  WebKit entry point for nee. The first line of `reader.js` identifies this change.
- The app includes the original chibi-yomi weights (renamed `yomi-int4.gguf`),
  `words.tsv`, and both WebAssembly builds for chibi-tts and chibi-yomi.
  The Relaxed SIMD modules retain their `_bg.wasm` names. The standard SIMD
  modules are renamed `chibi_tts_simd.wasm` and `chibi_yomi_simd.wasm`.
  All four modules are unmodified.

## Typefaces

The wordmark uses outlines from Fredoka. The website also serves the Latin subsets of Geist and Instrument Serif.

- Fredoka © 2016 The Fredoka Project Authors · [SIL Open Font License 1.1](https://github.com/google/fonts/blob/main/ofl/fredoka/OFL.txt)
- Geist © 2024 The Geist Project Authors · [SIL Open Font License 1.1](https://github.com/google/fonts/blob/main/ofl/geist/OFL.txt)
- Instrument Serif © 2022 The Instrument Serif Project Authors · [SIL Open Font License 1.1](https://github.com/google/fonts/blob/main/ofl/instrumentserif/OFL.txt)
