import { Speaker } from "chibi-runtime/tts";
import { place } from "./node_modules/chibi-runtime/js/load.mjs";
import * as tts from "./node_modules/chibi-runtime/dist/tts/web/relaxed/chibi_tts.js";
import * as yomi from "./node_modules/chibi-runtime/dist/yomi/web/relaxed/chibi_yomi.js";

// Import only the synchronous bindings. WebKit receives the signed files in memory and never loads a URL.
globalThis.loadSpeaker = (ttsModule, ttsModel, yomiModule, yomiModel, words) => {
    yomi.initSync({ module: Uint8Array.fromBase64(yomiModule) });
    place({ reserve: yomi.reserve, wasm_memory: yomi.wasm_memory }, Uint8Array.fromBase64(yomiModel));
    const reader = yomi.Reader.from_reserved();
    reader.set_dictionary(words);

    tts.initSync({ module: Uint8Array.fromBase64(ttsModule) });
    place({ reserve: tts.reserve, wasm_memory: tts.wasm_memory }, Uint8Array.fromBase64(ttsModel));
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
