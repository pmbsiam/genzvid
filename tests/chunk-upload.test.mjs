import test from "node:test";
import assert from "node:assert/strict";
import { uploadChunks } from "../chunk-upload.js?v=71c75e4b85dc6b3c";

const CHUNK = 19 * 1024 * 1024;
function fakeFile() {
  return {
    name: "resume-test.mp4",
    type: "video/mp4",
    size: CHUNK + 1,
    slice() { return { arrayBuffer: async () => new Uint8Array([1, 2, 3]).buffer }; }
  };
}
function response(ok, body = {}) {
  return { ok, status: ok ? 200 : 503, json: async () => body };
}
function harness({ abortOnFirstChunk = false, failFirstChunk = false } = {}) {
  const uploaded = new Set();
  const attempts = new Map();
  const calls = [];
  const controller = new AbortController();
  const request = async (_user, url, options = {}) => {
    calls.push(url);
    if (url.includes("/begin")) return response(true, {
      id: "upload-1", chunkSize: CHUNK, totalChunks: 2,
      parts: [...uploaded].map(index => ({ index }))
    });
    if (url.includes("/chunk")) {
      const index = Number(new URL(url).searchParams.get("index"));
      const count = (attempts.get(index) || 0) + 1;
      attempts.set(index, count);
      if (failFirstChunk && index === 0 && count === 1) return response(false, { error: "temporary failure" });
      uploaded.add(index);
      if (abortOnFirstChunk && index === 0 && count === 1) controller.abort();
      return response(true);
    }
    if (url.includes("/finalize")) return response(true, { url: "https://cdn.example.test/video.mp4" });
    throw new Error("Unexpected upload request");
  };
  return { uploaded, attempts, calls, controller, request };
}
const status = () => ({ textContent: "" });
const options = (h, signal) => ({
  file: fakeFile(), endpoint: "https://api.example.test/gen-upload",
  channel: "channel-1", getUser: () => ({ uid: "user-1" }), request: h.request,
  status: status(), signal
});

test("chunk uploader retries a transient failed part and finalizes only after success", async () => {
  const h = harness({ failFirstChunk: true });
  const result = await uploadChunks(options(h));
  assert.equal(result.url, "https://cdn.example.test/video.mp4");
  assert.equal(h.attempts.get(0), 2);
  assert.equal(h.uploaded.size, 2);
  assert.ok(h.calls.some(url => url.includes("/finalize")));
});

test("paused upload resumes by skipping server-confirmed parts", async () => {
  const h = harness({ abortOnFirstChunk: true });
  await assert.rejects(uploadChunks(options(h, h.controller.signal)), /Upload paused/);
  assert.deepEqual([...h.uploaded], [0]);
  const resumed = await uploadChunks(options(h));
  assert.equal(resumed.url, "https://cdn.example.test/video.mp4");
  assert.equal(h.attempts.get(0), 1);
  assert.equal(h.attempts.get(1), 1);
  assert.equal(h.uploaded.size, 2);
});

test("chunk uploader refuses a changed or missing account before creating a session", async () => {
  const h = harness();
  await assert.rejects(uploadChunks({ ...options(h), getUser: () => null }), /Sign in first/);
  assert.equal(h.calls.length, 0);
});
