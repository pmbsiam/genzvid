import test from "node:test";
import assert from "node:assert/strict";
import { validateImageAlbum } from "../create-studio.js";

const image = index => ({ name: `photo-${index}.png`, type: "image/png" });
const video = { name: "clip.mp4", type: "video/mp4" };

test("community image albums accept one through ten images", () => {
  assert.equal(validateImageAlbum([image(1)]).length, 1);
  assert.equal(validateImageAlbum(Array.from({ length: 10 }, (_, i) => image(i))).length, 10);
});

test("community albums reject more than ten items", () => {
  assert.throws(() => validateImageAlbum(Array.from({ length: 11 }, (_, i) => image(i))), /up to 10/);
});

test("multi-item albums reject mixed image and video files but allow a single video post", () => {
  assert.throws(() => validateImageAlbum([image(1), video]), /images only/);
  assert.deepEqual(validateImageAlbum([video]), [video]);
});
