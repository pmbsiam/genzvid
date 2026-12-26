import test from "node:test";
import assert from "node:assert/strict";
import { combineCapturedImage } from "../camera-capture-core.mjs";

const image = name => ({ name, type: "image/jpeg" });

test("camera photos join existing multi-image selections", () => {
  const result = combineCapturedImage([image("one.jpg")], image("two.jpg"), { multiple: true, max: 10 });
  assert.deepEqual(result.map(file => file.name), ["one.jpg", "two.jpg"]);
});

test("single-file formats replace the previous file with the captured photo", () => {
  const result = combineCapturedImage([image("old.jpg")], image("new.jpg"), { multiple: false, max: 1 });
  assert.deepEqual(result.map(file => file.name), ["new.jpg"]);
});

test("camera capture rejects non-image files and over-limit albums", () => {
  assert.throws(() => combineCapturedImage([], { type: "video/mp4" }), /photo captured/);
  assert.throws(() => combineCapturedImage([image("a.jpg")], image("b.jpg"), { max: 1 }), /up to 1/);
});
