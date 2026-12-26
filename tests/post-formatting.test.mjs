import test from "node:test";
import assert from "node:assert/strict";
import { formatPostText } from "../post-formatting.mjs";

test("post formatter renders safe bold, italic, strike and inline code", () => {
  const html = formatPostText("**bold** *italic* ~~removed~~ `code`");
  assert.match(html, /<strong>bold<\/strong>/);
  assert.match(html, /<em>italic<\/em>/);
  assert.match(html, /<del>removed<\/del>/);
  assert.match(html, /<code>code<\/code>/);
});

test("link posts linkify HTTPS URLs and reject unsafe schemes", () => {
  const html = formatPostText("Visit https://example.com and javascript:alert(1)");
  assert.match(html, /href="https:\/\/example\.com\/?"/);
  assert.match(html, /rel="noopener noreferrer"/);
  assert.doesNotMatch(html, /href="javascript:/);
});

test("post formatter escapes HTML and renders bullet and numbered lists", () => {
  assert.match(formatPostText("<img src=x onerror=alert(1)>"), /&lt;img/);
  assert.match(formatPostText("- first\n- second"), /<ul><li>first<\/li><li>second<\/li><\/ul>/);
  assert.match(formatPostText("1. first\n2. second"), /<ol>/);
});

test("table posts limit rows and columns and escape cell content", () => {
  const html = formatPostText("[Table]\nName\tValue\n<script>\t1");
  assert.match(html, /<th>Name<\/th>/);
  assert.match(html, /&lt;script&gt;/);
  assert.doesNotMatch(html, /<script>/);
});

test("post formatter renders @handles as internal mention links without linking email addresses", () => {
  const html = formatPostText("Hello @PMB_SIAM and email user@example.com");
  assert.match(html, /href="\/@PMB_SIAM"/);
  assert.match(html, /class="post-mention"/);
  assert.doesNotMatch(html, /href="\/@example/);
});

test("post formatter does not partially link overlong mention handles", () => {
  const overlong = "@" + "a".repeat(41);
  const html = formatPostText(overlong + " @valid_1");
  assert.equal((html.match(/class="post-mention"/g) || []).length, 1);
  assert.match(html, /href="\/@valid_1"/);
});
