const test = require("node:test");
const assert = require("node:assert");
const Core = require("../Extension/Resources/content.js");

test("joins subtitle lines into one", () => {
  assert.strictEqual(Core.normalize(["Where are you going", "tonight?"]), "Where are you going tonight?");
});
test("drops empty lines and extra spaces", () => {
  assert.strictEqual(Core.normalize(["  Hey,   Scott. ", ""]), "Hey, Scott.");
});
test("removes speaker labels", () => {
  assert.strictEqual(Core.normalize(["STILES: Dude, wake up."]), "Dude, wake up.");
});
test("keeps sound captions", () => {
  assert.strictEqual(Core.normalize(["[wolf howling]"]), "[wolf howling]");
});
test("two speakers with dashes", () => {
  assert.strictEqual(Core.normalize(["- You okay?", "- Yeah."]), "You okay? — Yeah.");
});
test("places line below the subtitle when it fits", () => {
  assert.deepStrictEqual(Core.placement({ top: 600, bottom: 640 }, 30, 800), { top: 644, where: "below" });
});
test("places line above when there's no room below", () => {
  assert.deepStrictEqual(Core.placement({ top: 760, bottom: 790 }, 30, 800), { top: 726, where: "above" });
});
test("strips cue markup", () => {
  assert.strictEqual(Core.cuePlain("<i>Scott?</i> &amp; Stiles"), "Scott? & Stiles");
});
test("dual cue: English lines then styled translation", () => {
  assert.strictEqual(Core.dualCueText("You make the cut,\nyou play.", "你入选了，就能上场。"),
    "You make the cut,\nyou play.\n<c.undertitle>你入选了，就能上场。</c>");
});
test("subtitle track languages map to Apple's names", () => {
  assert.strictEqual(Core.baseLanguage("en-US"), "en");
  assert.strictEqual(Core.baseLanguage("es-419"), "es");
  assert.strictEqual(Core.baseLanguage("ja"), "ja");
  assert.strictEqual(Core.baseLanguage("zh-TW"), "zh-Hant");
  assert.strictEqual(Core.baseLanguage("zh-Hans"), "zh");
  assert.strictEqual(Core.baseLanguage(""), "");
  assert.strictEqual(Core.baseLanguage("und"), "");
});
test("a cue showing our translation is left alone, however Safari formats it", () => {
  const orig = "Okay, obviously\nI'm kidding.";
  assert.strictEqual(Core.cueState(orig, Core.dualCueText(orig, "好吧，很明显我在开玩笑。")), "ours");
  assert.strictEqual(Core.cueState(orig, "Okay, obviously\nI'm kidding.\n好吧，很明显我在开玩笑。"), "ours");
  assert.strictEqual(Core.cueState(undefined, "Okay\n<c.undertitle>好</c>"), "ours");
});
test("a cue the site reset to its original gets the translation again", () => {
  assert.strictEqual(Core.cueState("Hi.", "Hi."), "reset");
});
test("a new cue, or a reused cue with a new line, starts fresh", () => {
  assert.strictEqual(Core.cueState(undefined, "Hi."), "new");
  assert.strictEqual(Core.cueState("Hi.", "Where is Scott?"), "new");
});
test("re-applying a translation never stacks it", () => {
  const orig = "Okay, obviously\nI'm kidding.";
  let text = orig;
  for (let i = 0; i < 5; i++) {
    const st = Core.cueState(orig, text);
    if (st !== "ours") text = Core.dualCueText(orig, "好吧，很明显我在开玩笑。");
  }
  assert.strictEqual(text.split("好吧").length - 1, 1);
});
