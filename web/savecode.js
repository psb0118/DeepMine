/* Deep Mine web preview save code.
 * Encodes the persistent save (core.exportSave()) as a copyable text code.
 * The code is versioned with a short prefix so old or unrelated text is
 * rejected instead of being loaded as a half-empty save.
 */
(function (root) {
  "use strict";

  const PREFIX = "DEEPMINE1:";
  const MAX_CODE_LENGTH = 200000;

  function toBase64(text) {
    if (root.btoa) return root.btoa(text);
    if (typeof Buffer !== "undefined") return Buffer.from(text, "binary").toString("base64");
    throw new Error("base64 unavailable");
  }

  function fromBase64(text) {
    if (root.atob) return root.atob(text);
    if (typeof Buffer !== "undefined") return Buffer.from(text, "base64").toString("binary");
    throw new Error("base64 unavailable");
  }

  function encode(save, lang) {
    if (!save || typeof save !== "object" || Array.isArray(save)) {
      throw new Error(lang === "en" ? "No save data." : "저장 데이터가 없습니다.");
    }
    const json = JSON.stringify(save);
    const bytes = encodeURIComponent(json);
    return PREFIX + toBase64(bytes);
  }

  function decode(code, lang) {
    const en = lang === "en";
    if (typeof code !== "string") return { ok: false, error: en ? "Enter a save code." : "저장 코드를 입력해 주세요." };
    const text = code.trim();
    if (!text) return { ok: false, error: en ? "Enter a save code." : "저장 코드를 입력해 주세요." };
    if (text.length > MAX_CODE_LENGTH) return { ok: false, error: en ? "The save code is too long." : "저장 코드가 너무 깁니다." };
    if (text.indexOf(PREFIX) !== 0) return { ok: false, error: en ? "Not a Deep Mine save code." : "Deep Mine 저장 코드가 아닙니다." };
    try {
      const body = text.slice(PREFIX.length).replace(/\s+/g, "");
      if (!body) return { ok: false, error: en ? "Could not read the save code." : "저장 코드를 읽을 수 없습니다." };
      const decoded = decodeURIComponent(fromBase64(body));
      const parsed = JSON.parse(decoded);
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        return { ok: false, error: en ? "The save data is not valid." : "저장 데이터가 올바르지 않습니다." };
      }
      return { ok: true, save: parsed };
    } catch (e) {
      return { ok: false, error: en ? "Could not read the save code." : "저장 코드를 읽을 수 없습니다." };
    }
  }

  const api = { PREFIX: PREFIX, MAX_CODE_LENGTH: MAX_CODE_LENGTH, encode: encode, decode: decode };
  root.DeepMineSaveCode = api;
  if (typeof module !== "undefined" && module.exports) module.exports = api;
})(typeof globalThis !== "undefined" ? globalThis : this);
