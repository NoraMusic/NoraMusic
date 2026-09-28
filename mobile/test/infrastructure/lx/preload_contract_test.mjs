import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { createContext, runInContext } from 'node:vm';

const kotlin = readFileSync(
  new URL('../../../android/app/src/main/kotlin/top/mynora/noramusic/lx/LxPreloadJs.kt', import.meta.url),
  'utf8',
);
const source = kotlin.split('"""')[1];
assert.ok(source, 'Test must execute the production preload');

function runtime(handler) {
  let done;
  let failed;
  const context = createContext({
    __nm_dispatch_done: (id, json) => done({ id, ...JSON.parse(json) }),
    __nm_dispatch_failed: (id, message) => failed(new Error(`${id}: ${message}`)),
  });
  runInContext(source, context, { timeout: 1000 });
  runInContext(`lx.on(lx.EVENT_NAMES.request, ${handler});`, context, { timeout: 1000 });
  return (musicInfo, quality) => new Promise((resolve, reject) => {
    done = resolve;
    failed = reject;
    context.__nm_dispatch('request-1', 'kw', 'musicUrl', musicInfo, quality);
  });
}

test('musicUrl receives info.musicInfo and info.type, not flattened fields', { timeout: 2000 }, async () => {
  const dispatch = runtime(`function (request) {
    if (request.source !== 'kw' || request.action !== 'musicUrl') throw Error('routing');
    if (request.info.type !== '320k') throw Error('missing requested quality');
    if (request.info.musicInfo.songmid !== '123') throw Error('missing song ID');
    if (request.info.musicInfo.meta.albumName !== 'Fixture') throw Error('lost metadata');
    if (request.info.musicInfo.quality !== undefined) throw Error('mutated metadata');
    return Promise.resolve('https://audio.example.invalid/song.mp3');
  }`);
  const envelope = await dispatch(
    JSON.stringify({ songmid: '123', meta: { albumName: 'Fixture' } }),
    '320k',
  );
  assert.deepEqual(envelope, {
    id: 'request-1',
    source: 'kw',
    action: 'musicUrl',
    data: { type: '320k', url: 'https://audio.example.invalid/song.mp3' },
  });
});

test('malformed musicInfo is rejected before invoking the script', { timeout: 2000 }, async () => {
  const dispatch = runtime(`function () {
    throw Error('handler must not run');
  }`);
  await assert.rejects(dispatch('{invalid', '128k'), /invalid musicInfo/);
  await assert.rejects(dispatch('[]', '128k'), /invalid musicInfo/);
  await assert.rejects(dispatch('null', '128k'), /invalid musicInfo/);
});

test('missing quality is rejected and requested quality survives script mutation', { timeout: 2000 }, async () => {
  const dispatch = runtime(`function (request) {
    request.info.type = 'flac';
    return 'https://audio.example.invalid/song.mp3';
  }`);
  await assert.rejects(dispatch('{"songmid":"123"}', ''), /invalid quality/);
  const envelope = await dispatch('{"songmid":"123"}', '128k');
  assert.equal(envelope.data.type, '128k');
});
