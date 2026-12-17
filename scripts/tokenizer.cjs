// Compile the pinned HF tokenizer's UTF-8 vocabulary and ordered BPE rules.
const fs = require("node:fs");
const dir = process.argv[2];
const {model, normalizer} = JSON.parse(fs.readFileSync(dir + "/tokenizer.json"));
if (model.type !== "BPE" || normalizer.content !== "▁") throw Error("Unexpected tokenizer");
const parts = [];
function u32(n) {
  if (!Number.isInteger(n)) throw Error("Unknown token");
  const b = Buffer.alloc(4);
  b.writeUInt32LE(n);
  parts.push(b);
}
u32(Object.keys(model.vocab).length);
for (const [word,id] of Object.entries(model.vocab)) {
  const b = Buffer.from(word);
  u32(id); u32(b.length); parts.push(b);
}
u32(model.merges.length);
for (const [a,b] of model.merges) {
  u32(model.vocab[a]); u32(model.vocab[b]); u32(model.vocab[a+b]);
}
fs.writeFileSync(dir + "/bpe.bin", Buffer.concat(parts));
