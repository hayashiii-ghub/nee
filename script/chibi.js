import { Speaker } from "chibi-runtime/tts";
import { place, relaxed } from "./node_modules/chibi-runtime/js/load.mjs";
import * as tts from "./node_modules/chibi-runtime/dist/tts/web/relaxed/chibi_tts.js";
import * as yomi from "./node_modules/chibi-runtime/dist/yomi/web/relaxed/chibi_yomi.js";

// Import only the synchronous bindings. WebKit receives the signed files in memory and never loads a URL.
globalThis.loadSpeaker = (files) => {
    // WebKit can update independently of macOS. Use chibi-runtime's feature probe for both modules.
    yomi.initSync({ module: Uint8Array.fromBase64(relaxed ? files.yomiRelaxed : files.yomiSIMD) });
    place({ reserve: yomi.reserve, wasm_memory: yomi.wasm_memory }, Uint8Array.fromBase64(files.yomiModel));
    const reader = yomi.Reader.from_reserved();
    reader.set_dictionary(files.words);

    tts.initSync({ module: Uint8Array.fromBase64(relaxed ? files.ttsRelaxed : files.ttsSIMD) });
    place({ reserve: tts.reserve, wasm_memory: tts.wasm_memory }, Uint8Array.fromBase64(files.ttsModel));
    const speaker = new Speaker(tts.Synthesizer.from_reserved(), reader);
    if (speaker.sampleRate !== 24000 || !["bright", "mio", "yamato"].every(v => speaker.voices.includes(v))) {
        throw new Error("Unexpected chibi-tts model");
    }
    return (text, voice) => {
        const { audio } = speaker.speak(text, { voice });
        const pcm = Int16Array.from(audio, value => Math.round(value * 32767));
        return new Uint8Array(pcm.buffer).toBase64();
    };
};
