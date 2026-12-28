/*! Modified by hayashiii for nee. Bundled simulacra-inc/chibi-runtime 0.2.0 (Apache-2.0) with an offline WebKit entry point. See LICENSE. */
(() => {
  var __esm = (fn, res, err) => () => {
    if (fn)
      try {
        res = fn(fn = 0);
      } catch (e) {
        err = [e];
      }
    if (err)
      throw err[0];
    return res;
  };

  // node_modules/chibi-runtime/dist/tts/web/relaxed/chibi_tts.js
  class Synthesizer {
    static __wrap(ptr) {
      let obj = Object.create(Synthesizer.prototype);
      return obj.__wbg_ptr = ptr, SynthesizerFinalization.register(obj, obj.__wbg_ptr, obj), obj;
    }
    __destroy_into_raw() {
      let ptr = this.__wbg_ptr;
      return this.__wbg_ptr = 0, SynthesizerFinalization.unregister(this), ptr;
    }
    free() {
      let ptr = this.__destroy_into_raw();
      wasm.__wbg_synthesizer_free(ptr, 0);
    }
    durations() {
      let ret = wasm.synthesizer_durations(this.__wbg_ptr);
      var v1 = getArrayU32FromWasm0(ret[0], ret[1]).slice();
      return wasm.__wbindgen_free(ret[0], ret[1] * 4, 4), v1;
    }
    static from_reserved() {
      let ret = wasm.synthesizer_from_reserved();
      if (ret[2])
        throw takeFromExternrefTable0(ret[1]);
      return Synthesizer.__wrap(ret[0]);
    }
    max_tokens() {
      return wasm.synthesizer_max_tokens(this.__wbg_ptr) >>> 0;
    }
    pitch_values() {
      return wasm.synthesizer_pitch_values(this.__wbg_ptr) >>> 0;
    }
    sample_rate() {
      return wasm.synthesizer_sample_rate(this.__wbg_ptr) >>> 0;
    }
    symbols() {
      let ret = wasm.synthesizer_symbols(this.__wbg_ptr);
      var v1 = getArrayJsValueFromWasm0(ret[0], ret[1]);
      return wasm.__wbindgen_free(ret[0], ret[1] * 4, 4), v1;
    }
    synthesize(ids, stress, voice, speed, pitch_shift, pitch_range, seed, noise, phase_white) {
      let val5 = +voice, val6 = +speed, val7 = +pitch_shift, val8 = +pitch_range, val9 = +seed, ptr0, len0, ptr1, len1, ptr2, len2, ptr3, len3;
      try {
        ptr0 = passArray32ToWasm0(ids, wasm.__wbindgen_malloc), len0 = WASM_VECTOR_LEN, ptr1 = passArray32ToWasm0(stress, wasm.__wbindgen_malloc), len1 = WASM_VECTOR_LEN, ptr2 = passArrayF32ToWasm0(noise, wasm.__wbindgen_malloc), len2 = WASM_VECTOR_LEN, ptr3 = passArrayF32ToWasm0(phase_white, wasm.__wbindgen_malloc), len3 = WASM_VECTOR_LEN;
      } catch (e) {
        if (ptr3)
          wasm.__wbindgen_free(ptr3, len3 * 4, 4);
        if (ptr2)
          wasm.__wbindgen_free(ptr2, len2 * 4, 4);
        if (ptr1)
          wasm.__wbindgen_free(ptr1, len1 * 4, 4);
        if (ptr0)
          wasm.__wbindgen_free(ptr0, len0 * 4, 4);
        throw e;
      }
      let ret = wasm.synthesizer_synthesize(this.__wbg_ptr, ptr0, len0, ptr1, len1, val5, val6, val7, val8, val9, ptr2, len2, ptr3, len3);
      if (ret[3])
        throw takeFromExternrefTable0(ret[2]);
      var v10 = getArrayF32FromWasm0(ret[0], ret[1]).slice();
      return wasm.__wbindgen_free(ret[0], ret[1] * 4, 4), v10;
    }
    voices() {
      let ret = wasm.synthesizer_voices(this.__wbg_ptr);
      var v1 = getArrayJsValueFromWasm0(ret[0], ret[1]);
      return wasm.__wbindgen_free(ret[0], ret[1] * 4, 4), v1;
    }
  }
  function reserve(length) {
    let ret = wasm.reserve(length);
    if (ret[2])
      throw takeFromExternrefTable0(ret[1]);
    return ret[0] >>> 0;
  }
  function wasm_memory() {
    return wasm.wasm_memory();
  }
  function __wbg_get_imports() {
    return {
      __proto__: null,
      "./chibi_tts_bg.js": {
        __proto__: null,
        __wbg_Error_208446807d0d1e30: function(arg0, arg1) {
          return Error(getStringFromWasm0(arg0, arg1));
        },
        __wbg___wbindgen_memory_17a1178bc3328ea3: function() {
          return wasm.memory;
        },
        __wbg___wbindgen_throw_4c88d8bf264fd984: function(arg0, arg1) {
          throw Error(getStringFromWasm0(arg0, arg1));
        },
        __wbindgen_generic_0000000000000001: function(arg0, arg1) {
          return getStringFromWasm0(arg0, arg1);
        },
        __wbindgen_init_externref_table: function() {
          let table = wasm.__wbindgen_externrefs;
          table.set(0, void 0), table.set(1024, void 0), table.set(1025, null), table.set(1026, !0), table.set(1027, !1);
        }
      }
    };
  }
  function getArrayF32FromWasm0(ptr, len) {
    return ptr = ptr >>> 0, getFloat32ArrayMemory0().subarray(ptr / 4, ptr / 4 + len);
  }
  function getArrayJsValueFromWasm0(ptr, len) {
    ptr = ptr >>> 0;
    let mem = getDataViewMemory0(), result = [];
    for (let i = ptr;i < ptr + 4 * len; i += 4)
      result.push(wasm.__wbindgen_externrefs.get(mem.getUint32(i, !0)));
    return wasm.__externref_drop_slice(ptr, len), result;
  }
  function getArrayU32FromWasm0(ptr, len) {
    return ptr = ptr >>> 0, getUint32ArrayMemory0().subarray(ptr / 4, ptr / 4 + len);
  }
  function getDataViewMemory0() {
    if (cachedDataViewMemory0 === null || cachedDataViewMemory0.buffer.detached === !0 || cachedDataViewMemory0.buffer.detached === void 0 && cachedDataViewMemory0.buffer !== wasm.memory.buffer)
      cachedDataViewMemory0 = new DataView(wasm.memory.buffer);
    return cachedDataViewMemory0;
  }
  function getFloat32ArrayMemory0() {
    if (cachedFloat32ArrayMemory0 === null || cachedFloat32ArrayMemory0.byteLength === 0)
      cachedFloat32ArrayMemory0 = new Float32Array(wasm.memory.buffer);
    return cachedFloat32ArrayMemory0;
  }
  function getStringFromWasm0(ptr, len) {
    return ptr = ptr >>> 0, decodeText(getUint8ArrayMemory0().subarray(ptr, ptr + len));
  }
  function getUint32ArrayMemory0() {
    if (cachedUint32ArrayMemory0 === null || cachedUint32ArrayMemory0.byteLength === 0)
      cachedUint32ArrayMemory0 = new Uint32Array(wasm.memory.buffer);
    return cachedUint32ArrayMemory0;
  }
  function getUint8ArrayMemory0() {
    if (cachedUint8ArrayMemory0 === null || cachedUint8ArrayMemory0.byteLength === 0)
      cachedUint8ArrayMemory0 = new Uint8Array(wasm.memory.buffer);
    return cachedUint8ArrayMemory0;
  }
  function passArray32ToWasm0(arg, malloc) {
    let ptr = malloc(arg.length * 4, 4) >>> 0;
    return getUint32ArrayMemory0().set(arg, ptr / 4), WASM_VECTOR_LEN = arg.length, ptr;
  }
  function passArrayF32ToWasm0(arg, malloc) {
    let ptr = malloc(arg.length * 4, 4) >>> 0;
    return getFloat32ArrayMemory0().set(arg, ptr / 4), WASM_VECTOR_LEN = arg.length, ptr;
  }
  function takeFromExternrefTable0(idx) {
    let value = wasm.__wbindgen_externrefs.get(idx);
    return wasm.__externref_table_dealloc(idx), value;
  }
  function decodeText(bytes) {
    if (numBytesDecoded += bytes.length, numBytesDecoded >= MAX_SAFARI_DECODE_BYTES)
      cachedTextDecoder = new TextDecoder("utf-8", { ignoreBOM: !0 }), cachedTextDecoder.decode(), numBytesDecoded = bytes.length;
    return cachedTextDecoder.decode(bytes);
  }
  function __wbg_finalize_init(instance, module) {
    return wasmInstance = instance, wasm = instance.exports, wasmModule = module, cachedDataViewMemory0 = null, cachedFloat32ArrayMemory0 = null, cachedFloat64ArrayMemory0 = null, cachedUint32ArrayMemory0 = null, cachedUint8ArrayMemory0 = null, wasm.__wbindgen_start(), wasm;
  }
  function initSync(module) {
    if (wasm !== void 0)
      return wasm;
    if (module !== void 0)
      if (Object.getPrototypeOf(module) === Object.prototype)
        ({ module } = module);
      else
        console.warn("using deprecated parameters for `initSync()`; pass a single object instead");
    let imports = __wbg_get_imports();
    if (!(module instanceof WebAssembly.Module))
      module = new WebAssembly.Module(module);
    let instance = new WebAssembly.Instance(module, imports);
    return __wbg_finalize_init(instance, module);
  }
  var SynthesizerFinalization, cachedDataViewMemory0 = null, cachedFloat32ArrayMemory0 = null, cachedFloat64ArrayMemory0 = null, cachedUint32ArrayMemory0 = null, cachedUint8ArrayMemory0 = null, cachedTextDecoder, MAX_SAFARI_DECODE_BYTES = 2146435072, numBytesDecoded = 0, WASM_VECTOR_LEN = 0, wasmModule, wasmInstance, wasm;
  var init_chibi_tts = __esm(() => {
    if (Symbol.dispose)
      Synthesizer.prototype[Symbol.dispose] = Synthesizer.prototype.free;
    SynthesizerFinalization = typeof FinalizationRegistry > "u" ? { register: () => {}, unregister: () => {} } : new FinalizationRegistry((ptr) => wasm.__wbg_synthesizer_free(ptr, 1));
    cachedTextDecoder = new TextDecoder("utf-8", { ignoreBOM: !0 });
    cachedTextDecoder.decode();
  });

  // node_modules/chibi-runtime/dist/yomi/web/relaxed/chibi_yomi.js
  class Reader {
    static __wrap(ptr) {
      let obj = Object.create(Reader.prototype);
      return obj.__wbg_ptr = ptr, ReaderFinalization.register(obj, obj.__wbg_ptr, obj), obj;
    }
    __destroy_into_raw() {
      let ptr = this.__wbg_ptr;
      return this.__wbg_ptr = 0, ReaderFinalization.unregister(this), ptr;
    }
    free() {
      let ptr = this.__destroy_into_raw();
      wasm2.__wbg_reader_free(ptr, 0);
    }
    add_word(word, reading) {
      let ptr0, len0, ptr1, len1;
      try {
        ptr0 = passStringToWasm0(word, wasm2.__wbindgen_malloc, wasm2.__wbindgen_realloc), len0 = WASM_VECTOR_LEN2, ptr1 = passStringToWasm0(reading, wasm2.__wbindgen_malloc, wasm2.__wbindgen_realloc), len1 = WASM_VECTOR_LEN2;
      } catch (e) {
        if (ptr1)
          wasm2.__wbindgen_free(ptr1, len1 * 1, 1);
        if (ptr0)
          wasm2.__wbindgen_free(ptr0, len0 * 1, 1);
        throw e;
      }
      let ret = wasm2.reader_add_word(this.__wbg_ptr, ptr0, len0, ptr1, len1);
      if (ret[1])
        throw takeFromExternrefTable02(ret[0]);
    }
    static from_reserved() {
      let ret = wasm2.reader_from_reserved();
      if (ret[2])
        throw takeFromExternrefTable02(ret[1]);
      return Reader.__wrap(ret[0]);
    }
    read(text) {
      let deferred2_0, deferred2_1;
      try {
        let ptr0 = passStringToWasm0(text, wasm2.__wbindgen_malloc, wasm2.__wbindgen_realloc), len0 = WASM_VECTOR_LEN2, ret = wasm2.reader_read(this.__wbg_ptr, ptr0, len0);
        return deferred2_0 = ret[0], deferred2_1 = ret[1], getStringFromWasm02(ret[0], ret[1]);
      } finally {
        wasm2.__wbindgen_free(deferred2_0, deferred2_1, 1);
      }
    }
    read_layer1(text) {
      let deferred2_0, deferred2_1;
      try {
        let ptr0 = passStringToWasm0(text, wasm2.__wbindgen_malloc, wasm2.__wbindgen_realloc), len0 = WASM_VECTOR_LEN2, ret = wasm2.reader_read_layer1(this.__wbg_ptr, ptr0, len0);
        return deferred2_0 = ret[0], deferred2_1 = ret[1], getStringFromWasm02(ret[0], ret[1]);
      } finally {
        wasm2.__wbindgen_free(deferred2_0, deferred2_1, 1);
      }
    }
    set_dictionary(tsv) {
      let ptr0 = passStringToWasm0(tsv, wasm2.__wbindgen_malloc, wasm2.__wbindgen_realloc), len0 = WASM_VECTOR_LEN2, ret = wasm2.reader_set_dictionary(this.__wbg_ptr, ptr0, len0);
      if (ret[2])
        throw takeFromExternrefTable02(ret[1]);
      return ret[0] >>> 0;
    }
  }
  function reserve2(length) {
    let ret = wasm2.reserve(length);
    if (ret[2])
      throw takeFromExternrefTable02(ret[1]);
    return ret[0] >>> 0;
  }
  function wasm_memory2() {
    return wasm2.wasm_memory();
  }
  function __wbg_get_imports2() {
    return {
      __proto__: null,
      "./chibi_yomi_bg.js": {
        __proto__: null,
        __wbg_Error_208446807d0d1e30: function(arg0, arg1) {
          return Error(getStringFromWasm02(arg0, arg1));
        },
        __wbg___wbindgen_memory_17a1178bc3328ea3: function() {
          return wasm2.memory;
        },
        __wbg___wbindgen_throw_4c88d8bf264fd984: function(arg0, arg1) {
          throw Error(getStringFromWasm02(arg0, arg1));
        },
        __wbindgen_init_externref_table: function() {
          let table = wasm2.__wbindgen_externrefs;
          table.set(0, void 0), table.set(1024, void 0), table.set(1025, null), table.set(1026, !0), table.set(1027, !1);
        }
      }
    };
  }
  function getStringFromWasm02(ptr, len) {
    return ptr = ptr >>> 0, decodeText2(getUint8ArrayMemory02().subarray(ptr, ptr + len));
  }
  function getUint8ArrayMemory02() {
    if (cachedUint8ArrayMemory02 === null || cachedUint8ArrayMemory02.byteLength === 0)
      cachedUint8ArrayMemory02 = new Uint8Array(wasm2.memory.buffer);
    return cachedUint8ArrayMemory02;
  }
  function passStringToWasm0(arg, malloc, realloc) {
    if (realloc === void 0) {
      let buf = cachedTextEncoder.encode(arg), ptr = malloc(buf.length, 1) >>> 0;
      return getUint8ArrayMemory02().subarray(ptr, ptr + buf.length).set(buf), WASM_VECTOR_LEN2 = buf.length, ptr;
    }
    let len = arg.length, ptr = malloc(len, 1) >>> 0, mem = getUint8ArrayMemory02(), offset = 0;
    for (;offset < len; offset++) {
      let code = arg.charCodeAt(offset);
      if (code > 127)
        break;
      mem[ptr + offset] = code;
    }
    if (offset !== len) {
      if (offset !== 0)
        arg = arg.slice(offset);
      ptr = realloc(ptr, len, len = offset + arg.length * 3, 1) >>> 0;
      let view = getUint8ArrayMemory02().subarray(ptr + offset, ptr + len), ret = cachedTextEncoder.encodeInto(arg, view);
      offset += ret.written, ptr = realloc(ptr, len, offset, 1) >>> 0;
    }
    return WASM_VECTOR_LEN2 = offset, ptr;
  }
  function takeFromExternrefTable02(idx) {
    let value = wasm2.__wbindgen_externrefs.get(idx);
    return wasm2.__externref_table_dealloc(idx), value;
  }
  function decodeText2(bytes) {
    if (numBytesDecoded2 += bytes.length, numBytesDecoded2 >= MAX_SAFARI_DECODE_BYTES2)
      cachedTextDecoder2 = new TextDecoder("utf-8", { ignoreBOM: !0 }), cachedTextDecoder2.decode(), numBytesDecoded2 = bytes.length;
    return cachedTextDecoder2.decode(bytes);
  }
  function __wbg_finalize_init2(instance, module) {
    return wasmInstance2 = instance, wasm2 = instance.exports, wasmModule2 = module, cachedFloat64ArrayMemory02 = null, cachedUint8ArrayMemory02 = null, wasm2.__wbindgen_start(), wasm2;
  }
  function initSync2(module) {
    if (wasm2 !== void 0)
      return wasm2;
    if (module !== void 0)
      if (Object.getPrototypeOf(module) === Object.prototype)
        ({ module } = module);
      else
        console.warn("using deprecated parameters for `initSync()`; pass a single object instead");
    let imports = __wbg_get_imports2();
    if (!(module instanceof WebAssembly.Module))
      module = new WebAssembly.Module(module);
    let instance = new WebAssembly.Instance(module, imports);
    return __wbg_finalize_init2(instance, module);
  }
  var ReaderFinalization, cachedFloat64ArrayMemory02 = null, cachedUint8ArrayMemory02 = null, cachedTextDecoder2, MAX_SAFARI_DECODE_BYTES2 = 2146435072, numBytesDecoded2 = 0, cachedTextEncoder, WASM_VECTOR_LEN2 = 0, wasmModule2, wasmInstance2, wasm2;
  var init_chibi_yomi = __esm(() => {
    if (Symbol.dispose)
      Reader.prototype[Symbol.dispose] = Reader.prototype.free;
    ReaderFinalization = typeof FinalizationRegistry > "u" ? { register: () => {}, unregister: () => {} } : new FinalizationRegistry((ptr) => wasm2.__wbg_reader_free(ptr, 1));
    cachedTextDecoder2 = new TextDecoder("utf-8", { ignoreBOM: !0 });
    cachedTextDecoder2.decode();
    cachedTextEncoder = /* @__PURE__ */ new TextEncoder;
    if (!("encodeInto" in cachedTextEncoder))
      cachedTextEncoder.encodeInto = function(arg, view) {
        let buf = cachedTextEncoder.encode(arg);
        return view.set(buf), {
          read: arg.length,
          written: buf.length
        };
      };
  });

  // node_modules/chibi-runtime/js/load.mjs
  var relaxed = (() => {
    try {
      return WebAssembly.validate(new Uint8Array([
        0,
        97,
        115,
        109,
        1,
        0,
        0,
        0,
        1,
        5,
        1,
        96,
        0,
        1,
        123,
        3,
        2,
        1,
        0,
        10,
        15,
        1,
        13,
        0,
        65,
        1,
        253,
        15,
        65,
        2,
        253,
        15,
        253,
        128,
        2,
        11
      ]));
    } catch {
      return !1;
    }
  })();
  function place(module, bytes) {
    let pointer = module.reserve(bytes.length);
    new Uint8Array(module.wasm_memory().buffer, pointer, bytes.length).set(bytes);
  }

  // node_modules/chibi-runtime/js/frontend.js
  var PUNCTUATION = ["_", "?", "!"], BOUNDARY_MARKS = { "#": "<sp>", sp: "<sp>", _: "_", pau: "_", "?": "?", "!": "!" }, IGNORED_MARKS = /* @__PURE__ */ new Set(["{", "}", "^", "$"]), ALLOPHONES = {
    Nd: "N",
    Ng: "N",
    Nm: "N",
    Npl: "N",
    Nq: "N",
    Nr: "N",
    clk: "cl",
    clp: "cl",
    clq: "cl",
    cls: "cl",
    clt: "cl",
    clv: "cl"
  }, PITCH = { "0": 1, "1": 2 }, RANK = { ["<sp>"]: 0, _: 1, "?": 2, "!": 2 };
  function tokenizer(symbols) {
    let id = new Map(symbols.map((symbol, index) => [symbol, index])), specials = /* @__PURE__ */ new Set(["<pad>", "<bos>", "<eos>", "<sp>", "<unk>", ...PUNCTUATION]), phones = new Set(symbols.filter((symbol) => !specials.has(symbol)));
    return function(marks) {
      let out = ["<bos>"], stress = [0], unknown = [], boundary = (token) => {
        let last = out[out.length - 1];
        if (last === "<bos>")
          return;
        if (last === "<sp>" || PUNCTUATION.includes(last)) {
          if (RANK[token] > RANK[last])
            out[out.length - 1] = token;
          return;
        }
        out.push(token), stress.push(0);
      };
      for (let mark of marks) {
        if (IGNORED_MARKS.has(mark))
          continue;
        if (mark in BOUNDARY_MARKS) {
          boundary(BOUNDARY_MARKS[mark]);
          continue;
        }
        let colon = mark.lastIndexOf(":"), phone = colon > 0 ? mark.slice(0, colon) : mark, level = colon > 0 ? mark.slice(colon + 1) : "";
        if (phone = ALLOPHONES[phone] || phone, !phones.has(phone))
          unknown.push(phone), phone = "<unk>";
        out.push(phone), stress.push(PITCH[level] || 0);
      }
      while (out[out.length - 1] === "<sp>")
        out.pop(), stress.pop();
      if (out.push("<eos>"), stress.push(0), !out.some((s) => phones.has(s) || s === "<unk>"))
        return null;
      return { symbols: out, ids: out.map((s) => id.get(s)), stress, unknown };
    };
  }
  var LOW = 1, HIGH = 2, FALL = 3, MORA_END = /* @__PURE__ */ new Set(["a", "i", "u", "e", "o", "A", "I", "U", "E", "O", "N", "cl"]), FOLD = { A: "a", I: "i", U: "u", E: "e", O: "o" }, VOICELESS_ONSETS = /* @__PURE__ */ new Set(["k", "s", "t", "h", "p", "f", "sh", "ch", "ts", "ky", "hy", "py", "fy", "ty", "kw"]), FRICATIVES = /* @__PURE__ */ new Set(["s", "sh", "h", "f", "hy", "fy"]), FINAL = /* @__PURE__ */ new Set(["_", "?", "!", "<eos>"]), PAUSE_READINGS = /* @__PURE__ */ new Set(["、", "？", "?", "！", "!"]);
  function nucleusFlags(words) {
    let phrases = [], pause = !1;
    for (let line of words.split(`
`)) {
      if (!line)
        continue;
      let [read, pron, accent, morae, chain] = line.split("\t");
      if (Number(morae) === 0) {
        pause = pause || PAUSE_READINGS.has(read) || PAUSE_READINGS.has(pron);
        continue;
      }
      if (phrases.length && Number(chain) === 1 && !pause)
        phrases[phrases.length - 1][0] += Number(morae);
      else
        phrases.push([Number(morae), Number(accent)]);
      pause = !1;
    }
    return phrases.flatMap(([morae, accent]) => Array.from({ length: morae }, (_, k) => k + 1 === accent));
  }
  function fallsWithinPhrases(phones) {
    let flags = [], phrase = [];
    return phones.symbols.forEach((s, i) => {
      if (MORA_END.has(s))
        phrase.push(phones.stress[i]);
      else if (s === "<sp>" || s === "<eos>" || PUNCTUATION.includes(s)) {
        for (let k = 0;k + 1 < phrase.length; k++)
          flags.push(phrase[k] === HIGH && phrase[k + 1] === LOW);
        if (phrase.length)
          flags.push(!1);
        phrase = [];
      }
    }), flags;
  }
  function reader(symbols) {
    let tokenize = tokenizer(symbols), id = new Map(symbols.map((symbol, index) => [symbol, index])), specials = /* @__PURE__ */ new Set(["<pad>", "<bos>", "<eos>", "<sp>", "<unk>", ...PUNCTUATION]), phones = new Set(symbols.filter((symbol) => !specials.has(symbol))), result = (symbols, stress, unknown) => ({ symbols, ids: symbols.map((s) => id.get(s)), stress, unknown });
    function markNuclei(tokens, flags) {
      let morae = [], onset = [];
      if (tokens.symbols.forEach((s, i) => {
        if (MORA_END.has(s))
          morae.push([...onset, i]), onset = [];
        else if (phones.has(s) || s === "<unk>")
          onset.push(i);
      }), morae.length !== flags.length)
        return null;
      let stress = tokens.stress.slice();
      return morae.forEach((mora, k) => {
        if (flags[k]) {
          for (let i of mora)
            if (stress[i] === HIGH)
              stress[i] = FALL;
        }
      }), result(tokens.symbols.map((s) => FOLD[s] || s), stress, tokens.unknown);
    }
    function devoice(symbols, stress) {
      let morae = [], onset = [];
      symbols.forEach((s, i) => {
        if (s === "<sp>" || s === "<eos>" || PUNCTUATION.includes(s)) {
          let last = morae[morae.length - 1];
          if (last && (last.after === "" || last.after === "<sp>"))
            last.after = s;
          return;
        }
        if (MORA_END.has(s))
          morae.push({ onset, end: i, pitch: stress[i], after: "" }), onset = [];
        else if (phones.has(s))
          onset.push(s);
      });
      let out = symbols.slice(), done = morae.map(() => !1), candidate = (m) => (out[m.end] === "i" || out[m.end] === "u") && m.onset.length > 0 && VOICELESS_ONSETS.has(m.onset[m.onset.length - 1]), canGo = (k) => {
        let m = morae[k];
        if (FINAL.has(m.after) || k + 1 === morae.length)
          return m.onset[m.onset.length - 1] === "s" && out[m.end] === "u";
        let next = morae[k + 1];
        return m.pitch !== FALL && symbols[next.end] !== "cl" && next.onset.length > 0 && VOICELESS_ONSETS.has(next.onset[0]);
      }, k = 0;
      while (k < morae.length) {
        if (!candidate(morae[k]) || k && done[k - 1] || !canGo(k)) {
          k += 1;
          continue;
        }
        let next = k + 1 < morae.length ? morae[k + 1] : null;
        if (next && !FINAL.has(morae[k].after) && FRICATIVES.has(next.onset[0]) && candidate(next) && canGo(k + 1)) {
          done[k + 1] = !0, k += 2;
          continue;
        }
        done[k] = !0, k += 1;
      }
      return morae.forEach((m, j) => {
        if (done[j])
          out[m.end] = out[m.end].toUpperCase();
      }), out;
    }
    function modelInput(layer, pitch, pitchLevels, unknown) {
      let stress = pitchLevels === 4 ? pitch.slice() : pitch.map((s) => s === FALL ? HIGH : s);
      return result(devoice(layer, pitch), stress, unknown);
    }
    function layer1(marks, words) {
      let tokens = tokenize(marks);
      if (!tokens)
        return null;
      return markNuclei(tokens, nucleusFlags(words)) || markNuclei(tokens, fallsWithinPhrases(tokens));
    }
    function read(marks, words, pitchLevels) {
      let layer = layer1(marks, words);
      return layer && modelInput(layer.symbols, layer.stress, pitchLevels, layer.unknown);
    }
    return read.layer1 = layer1, read.fromLayer1 = (layer, pitch, pitchLevels) => {
      let unknown = [], named = layer.map((s) => id.has(s) ? s : (unknown.push(s), "<unk>"));
      if (!named.some((s) => phones.has(s) || s === "<unk>"))
        return null;
      return modelInput(named, pitch, pitchLevels, unknown);
    }, read;
  }
  var ENDS = "。．！？!?…", OPENING = "「『（(【〈《“‘", CLOSING = `」』）)】〉》"'”’`, SPACE = /[\s﻿]+/g, decimalPoint = (chars, i) => chars[i] === "．" && i > 0 && i < chars.length - 1 && /\p{Nd}/u.test(chars[i - 1]) && /\p{Nd}/u.test(chars[i + 1]);
  function sentences(text) {
    let parts = [];
    for (let line of text.split(/[\r\n]+/)) {
      let chars = [...line.replace(SPACE, " ").trim()], current = "", depth = 0, ended = !1;
      if (chars.forEach((char, i) => {
        if (ended && (CLOSING.includes(char) || ENDS.includes(char))) {
          parts[parts.length - 1] += char;
          return;
        }
        if (ended = !1, current += char, OPENING.includes(char))
          depth += 1;
        else if (CLOSING.includes(char) && depth)
          depth -= 1;
        else if (ENDS.includes(char) && !depth && !decimalPoint(chars, i))
          parts.push(current), current = "", ended = !0;
      }), current.trim())
        parts.push(current);
    }
    let merged = [];
    for (let part of parts)
      if (merged.length && !/[\p{L}\p{N}]/u.test(part))
        merged[merged.length - 1] += part;
      else
        merged.push(part);
    return merged.filter((part) => /[\p{L}\p{N}]/u.test(part)).map((part) => part.trim());
  }
  function finished(text) {
    let body = text.replace(/[\s﻿]+$/, "");
    if (!body)
      return text;
    let end = body.length;
    while (end > 0 && CLOSING.includes(body[end - 1]))
      end -= 1;
    let last = body.slice(end - 1, end);
    return (ENDS + "、，,").includes(last) && last ? text : body + "。";
  }
  function shorter(text) {
    let pieces = text.split(/(?<=[、，,；;：:])/).filter((piece) => piece);
    if (pieces.length > 1)
      return pieces;
    let chars = [...text];
    if (chars.length < 2)
      return [];
    let half = Math.ceil(chars.length / 2);
    return [chars.slice(0, half).join(""), chars.slice(half).join("")];
  }

  // node_modules/chibi-runtime/js/tts.mjs
  var PITCH2 = ["", "L", "H", "F"], PEAK = 0.99;
  function checked(layer) {
    let { symbols, pitch } = layer;
    if (!Array.isArray(symbols) || !Array.isArray(pitch) || symbols.length !== pitch.length)
      throw Error(`the reader's layer 1 needs as many pitch values as symbols; it has ${symbols?.length} symbols and ${pitch?.length} pitch values`);
    if (symbols[0] !== "<bos>" || symbols[symbols.length - 1] !== "<eos>")
      throw Error("the reader's layer 1 starts with <bos> and ends with <eos>");
    let wrong = pitch.find((value) => !Number.isInteger(value) || value < 0 || value >= PITCH2.length);
    if (wrong !== void 0)
      throw Error(`the reader's layer 1 has the pitch value ${wrong}; a pitch value is 0, 1, 2 or 3`);
    return layer;
  }

  class Speaker {
    constructor(synthesizer, reader2) {
      this.synthesizer = synthesizer, this.reader = reader2, this.voices = synthesizer.voices(), this.sampleRate = synthesizer.sample_rate(), this.maxTokens = synthesizer.max_tokens(), this.pitchValues = synthesizer.pitch_values(), this.frontend = reader(synthesizer.symbols());
    }
    utterances(sentence) {
      let read = this.reader.read_layer1(sentence.normalize("NFKC").trim()), layer = typeof read === "string" ? JSON.parse(read) : read, result = layer.symbols.length ? this.frontend.fromLayer1(checked(layer).symbols, layer.pitch, this.pitchValues) : null;
      if (!result)
        return [];
      if (result.ids.length <= this.maxTokens - 12)
        return [{ ids: result.ids, stress: result.stress, text: result.symbols.map((s, i) => s + PITCH2[result.stress[i]]).join(" ") }];
      return shorter(sentence).flatMap((part) => this.utterances(part));
    }
    synthesize(utterance, { voice = 0, speed = 1 } = {}) {
      let index = typeof voice === "number" ? voice : this.voices.indexOf(voice);
      if (index < 0 || index >= this.voices.length)
        throw Error(`no voice ${voice}; the voices are ${this.voices.join(", ")}`);
      return this.synthesizer.synthesize(Uint32Array.from(utterance.ids), Uint32Array.from(utterance.stress), index, speed, 0, 1, 0, new Float32Array(0), new Float32Array(0));
    }
    speak(text, options = {}) {
      let chunks = [], phonemes = [];
      for (let sentence of sentences(finished(text)))
        for (let utterance of this.utterances(sentence))
          chunks.push(this.synthesize(utterance, options)), phonemes.push({ sentence, text: utterance.text });
      if (!chunks.length)
        throw Error("chibi-tts reads Japanese sentences only.");
      let audio = new Float32Array(chunks.reduce((sum, c) => sum + c.length, 0)), offset = 0;
      for (let chunk of chunks)
        audio.set(chunk, offset), offset += chunk.length;
      return limitPeak(audio), { audio, sampleRate: this.sampleRate, phonemes };
    }
  }
  function limitPeak(audio) {
    let loudest = 0;
    for (let v of audio)
      loudest = Math.max(loudest, Math.abs(v));
    if (loudest > PEAK)
      for (let i = 0;i < audio.length; i++)
        audio[i] *= PEAK / loudest;
  }

  // chibi.js
  init_chibi_tts();
  init_chibi_yomi();
  globalThis.loadSpeaker = (files) => {
    initSync2({ module: Uint8Array.fromBase64(relaxed ? files.yomiRelaxed : files.yomiSIMD) }), place({ reserve: reserve2, wasm_memory: wasm_memory2 }, Uint8Array.fromBase64(files.yomiModel));
    let reader = Reader.from_reserved();
    reader.set_dictionary(files.words), initSync({ module: Uint8Array.fromBase64(relaxed ? files.ttsRelaxed : files.ttsSIMD) }), place({ reserve, wasm_memory }, Uint8Array.fromBase64(files.ttsModel));
    let speaker = new Speaker(Synthesizer.from_reserved(), reader);
    if (speaker.sampleRate !== 24000 || !["bright", "mio", "yamato"].every((v) => speaker.voices.includes(v)))
      throw Error("Unexpected chibi-tts model");
    return (text, voice) => {
      let { audio } = speaker.speak(text, { voice }), pcm = Int16Array.from(audio, (value) => Math.round(value * 32767));
      return new Uint8Array(pcm.buffer).toBase64();
    };
  };
})();
