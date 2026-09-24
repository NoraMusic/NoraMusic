#!/usr/bin/env node
/**
 * 从 酷我/酷狗/QQ/网易/咪咕 五个平台拉取真实推荐歌单(封面 + 歌曲信息 + 歌曲封面),
 * 生成本地 real-data.js 供 new-prototype 原型使用。
 *
 * 接口依据(与 reference-project/lx-music-mobile 的 musicSdk 一致):
 * - QQ:   c.y.qq.com/splcloud/fcg_get_diss_by_tag.fcg(歌单广场)+ c.y.qq.com/v8/fcg-bin/fcg_v8_playlist_cp.fcg(详情)
 *         歌曲封面 y.gtimg.cn/music/photo_new/T002R{size}M000{albummid}.jpg
 * - 酷我: wapi.kuwo.cn/api/pc/classify/playlist/getRcmPlayList(推荐)+ nplserver.kuwo.cn/pl.svc(详情)
 *         歌曲封面 search.kuwo.cn/r.s 搜索的 web_albumpic_short 字段
 * - 酷狗: www2.kugou.kugou.com/yueku/v9/special/getSpecial(列表)+ .../special/single/{id}-5-9999.html(内嵌 global.data)
 *         歌曲封面 trans_param.union_cover({size} 占位)
 * - 网易: music.163.com/api/toplist(官方榜单)+ music.163.com/api/playlist/detail?id=(详情,曲目含 album.picUrl)
 * - 咪咕: app.c.nf.migu.cn/pc/bmw/page-data/playlist-square-recommend/v1.0(推荐)
 *         + c.musicapp.migu.cn/MIGUM3.0/resource/playlist/v2.0(信息)+ app.c.nf.migu.cn/MIGUM3.0/resource/playlist/song/v2.0(曲目,含 img1)
 *
 * 用法: node fetch-real-data.mjs [每平台歌单数,默认2]
 * 输出: real-data.js(REAL_PLAYLISTS / REAL_SONGS / MOCK_COVERS,封面内嵌 base64,原型离线可用)
 */
import { execFileSync } from 'node:child_process';
import { writeFileSync, readFileSync, rmSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const HERE = dirname(fileURLToPath(import.meta.url));
const UA = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36';
const PER_PL = Number(process.argv[2]) || 2; /* 每个平台拉取的歌单数 */
const SONGS_PER_PL = 12;   /* 每个歌单嵌入的歌曲数 */
const PL_COVER = 320;      /* 歌单封面最长边 */
const SONG_COVER = 120;    /* 歌曲封面最长边 */
const CONCURRENCY = 4;     /* 封面下载并发 */

/* ---------------- 基础工具 ---------------- */
async function getJSON(url, headers = {}){
  const res = await fetch(url, { headers: { 'User-Agent': UA, ...headers } });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}
async function getText(url, headers = {}){
  const res = await fetch(url, { headers: { 'User-Agent': UA, ...headers } });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.text();
}
/* 平台返回的文本常带 HTML 实体与 <br>,统一清洗 */
function cleanText(s){
  return String(s == null ? '' : s)
    .replace(/<br\s*\/?>/gi, ' ')
    .replace(/&quot;/g, '"').replace(/&#0?39;|&apos;/g, "'")
    .replace(/&nbsp;/g, ' ').replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&amp;/g, '&')
    .replace(/\s+/g, ' ')
    .trim();
}
function fmtPlays(n){
  n = Number(n) || 0;
  if (n >= 1e8) return (n / 1e8).toFixed(1) + '亿';
  if (n >= 1e4) return Math.round(n / 1e4) + '万';
  return String(n);
}
/* 创作者昵称过滤:装饰符号名或机器人名回退为平台默认 */
function niceName(s, fallback){
  s = cleanText(s);
  const real = s.match(/[\u4e00-\u9fff\u3040-\u30ffa-zA-Z0-9]/g);
  return real && real.length >= Math.max(1, Math.ceil(s.length / 2)) ? s : fallback;
}
/* 原型展示用:跳过情绪过于负面的歌单名,让发现页气质更均衡 */
const SKIP_NAME = /伤感|失恋|丧|眼泪|泪|心痛|分手|寂寞|孤独|失眠|emo|心碎|绝望|促销|服装|店铺|商场|童装/i;

/* ---------------- 封面下载(带缓存与并发) ---------------- */
const coverCache = new Map(); /* url -> dataURI | null */
function downloadCover(url, size){
  const tmp = join('/tmp', `nm-cov-${Date.now()}-${Math.random().toString(36).slice(2, 8)}.jpg`);
  try {
    execFileSync('curl', ['-sL', '--max-time', '25', String(url).replace(/^http:/, 'https:'), '-o', tmp]);
    execFileSync('sips', ['-Z', String(size), '-s', 'format', 'jpeg', '-s', 'formatOptions', '58', tmp, '--out', tmp],
      { stdio: ['ignore', 'ignore', 'ignore'] });
    const buf = readFileSync(tmp);
    return buf.length > 300 ? 'data:image/jpeg;base64,' + buf.toString('base64') : null;
  } catch { return null; }
  finally { try { rmSync(tmp); } catch {} }
}
async function cover(url, size){
  if (!url) return null;
  if (coverCache.has(url)) return coverCache.get(url);
  const p = (async () => downloadCover(url, size))();
  coverCache.set(url, p);
  const v = await p;
  coverCache.set(url, v);
  return v;
}
async function pool(items, n, fn){
  const out = new Array(items.length);
  let i = 0;
  await Promise.all(Array.from({ length: n }, async () => {
    while (i < items.length){ const k = i++; out[k] = await fn(items[k], k); }
  }));
  return out;
}

/* ---------------- 歌曲去重入库 ---------------- */
const songCache = new Map(); /* title|artist -> song */
const allSongs = [];
async function internSong(src, raw){
  const key = raw.title + '|' + raw.artist;
  const hit = songCache.get(key);
  if (hit) return hit.id;
  /* 同步占位:id 与缓存必须先于 await 落位,否则并发下会重复发号 */
  const id = 'r' + String(allSongs.length + 1).padStart(3, '0');
  const song = {
    id, src,
    title: raw.title, artist: raw.artist,
    album: raw.album || '未知专辑',
    duration: Math.max(1, Math.round(Number(raw.duration) || 0)),
    img: null
  };
  songCache.set(key, song);
  allSongs.push(song);
  song.img = await cover(raw.coverUrl, SONG_COVER);
  return id;
}
async function buildPlaylist(src, meta, raws){
  const songIds = await pool(raws.slice(0, SONGS_PER_PL), CONCURRENCY, s => internSong(src, s));
  return {
    id: `real-${src}-${meta.seq}`,
    src,
    name: meta.name,
    creator: meta.creator,
    plays: meta.plays,
    count: meta.count,
    desc: meta.desc,
    img: await cover(meta.img, PL_COVER),
    songs: songIds
  };
}

/* ---------------- QQ音乐 ---------------- */
async function fetchQQ(seqStart){
  const tag = await getJSON(
    'https://c.y.qq.com/splcloud/fcgi-bin/fcg_get_diss_by_tag.fcg?format=json&inCharset=utf8&outCharset=utf-8&platform=yqq&needNewCode=0&categoryId=10000000&sortId=5&sin=0&ein=29',
    { Referer: 'https://y.qq.com/' }
  );
  const cands = [...tag.data.list].sort((a, b) => b.listennum - a.listennum);
  const out = [];
  for (const c of cands){
    if (out.length >= PER_PL) break;
    if (SKIP_NAME.test(c.dissname)) continue;
    try {
      const j = await getJSON(
        `https://c.y.qq.com/v8/fcg-bin/fcg_v8_playlist_cp.fcg?id=${c.dissid}&format=json&newsong=1`,
        { Referer: 'https://y.qq.com/' }
      );
      const cd = j?.data?.cdlist?.[0];
      if (!cd || !Array.isArray(cd.songlist) || cd.songlist.length < 8 || !cd.logo) continue;
      out.push(await buildPlaylist('tx', {
        seq: seqStart + out.length,
        name: cleanText(cd.dissname),
        creator: niceName(c.creator?.name || cd.nickname || cd.nick, 'QQ音乐用户'),
        plays: fmtPlays(cd.visitnum),
        count: Number(cd.total_song_num || cd.songnum || cd.songlist.length),
        desc: cleanText(cd.desc) || '来自 QQ音乐的推荐歌单。',
        img: cd.logo
      }, cd.songlist.map(s => ({
        title: cleanText(s.title || s.songname),
        artist: (s.singer || []).map(x => cleanText(x.name)).join('/'),
        album: cleanText(s.album?.name || s.albumname || ''),
        duration: s.interval,
        coverUrl: s.album?.mid ? `https://y.gtimg.cn/music/photo_new/T002R${SONG_COVER}x${SONG_COVER}M000${s.album.mid}.jpg` : null
      }))));
      console.log(`[QQ] ✓ ${cd.dissname}`);
    } catch (e) { console.error(`[QQ] 歌单 ${c.dissid} 失败:${e.message}`); }
  }
  return out;
}

/* ---------------- 酷我音乐 ---------------- */
/* search.kuwo.cn 返回类 JSON 文本(单引号),按 LX 的方式转双引号解析 */
function kwJSON(text){
  return JSON.parse(text.replace(/('(?=(,\s*')))|('(?=:))|((?<=([:,\s]))')|((?<=\{)')|('(?=\}))/g, '"'));
}
async function kwSongCover(title, artist){
  try {
    const text = await getText(
      `http://search.kuwo.cn/r.s?all=${encodeURIComponent(title + ' ' + (artist || '').split('/')[0])}&pn=0&rn=1&rformat=json&encoding=utf8&ver=mbox&vipver=MUSIC_8.7.7.0_BCS37&plat=pc&devid=28156413&ft=music&pay=0&needliveshow=0`
    );
    const short = kwJSON(text).abslist?.[0]?.web_albumpic_short;
    return short ? 'https://img1.kuwo.cn/star/albumcover/' + short : null;
  } catch { return null; }
}
async function fetchKW(seqStart){
  const j = await getJSON(
    `http://wapi.kuwo.cn/api/pc/classify/playlist/getRcmPlayList?loginUid=0&loginSid=0&appUid=76039576&pn=1&rn=30&order=hot`
  );
  const cands = j.data.data.filter(x => x.digest === '8' && Number(x.total) >= SONGS_PER_PL && x.img);
  const out = [];
  for (const c of cands){
    if (out.length >= PER_PL) break;
    if (SKIP_NAME.test(c.name)) continue;
    try {
      const d = await getJSON(
        `http://nplserver.kuwo.cn/pl.svc?op=getlistinfo&pid=${c.id}&pn=0&rn=${SONGS_PER_PL}&encode=utf8&keyset=pl2012&identity=kuwo&pcmp4=1&vipver=MUSIC_9.0.5.0_W1&newver=1`
      );
      if (d?.result !== 'ok' || !Array.isArray(d.musiclist) || d.musiclist.length < 8 || !d.pic) continue;
      const covers = await pool(d.musiclist, CONCURRENCY, s =>
        kwSongCover(cleanText(s.name), cleanText(String(s.artist || '').replace(/&/g, '/'))));
      out.push(await buildPlaylist('kw', {
        seq: seqStart + out.length,
        name: cleanText(d.title),
        creator: niceName(c.uname || d.uname, '酷我用户'),
        plays: fmtPlays(d.playnum),
        count: Number(d.total || c.total || d.musiclist.length),
        desc: cleanText(d.info) || '来自酷我音乐的推荐歌单。',
        img: d.pic
      }, d.musiclist.map((s, i) => ({
        title: cleanText(s.name),
        artist: cleanText(String(s.artist || '').replace(/&/g, '/')),
        album: cleanText(s.album || ''),
        duration: s.duration,
        coverUrl: covers[i]
      }))));
      console.log(`[酷我] ✓ ${d.title}`);
    } catch (e) { console.error(`[酷我] 歌单 ${c.id} 失败:${e.message}`); }
  }
  return out;
}

/* ---------------- 酷狗音乐 ---------------- */
async function fetchKG(seqStart){
  const j = await getJSON('http://www2.kugou.kugou.com/yueku/v9/special/getSpecial?is_ajax=1&cdn=cdn&t=5&c=&p=1');
  const cands = [...j.special_db].sort((a, b) =>
    parseFloat(b.total_play_count) - parseFloat(a.total_play_count));
  const out = [];
  for (const c of cands){
    if (out.length >= PER_PL) break;
    if (SKIP_NAME.test(c.specialname)) continue;
    try {
      const html = await getText(`http://www2.kugou.kugou.com/yueku/v9/special/single/${c.specialid}-5-9999.html`);
      const listM = html.match(/global\.data = (\[.+\]);/s);
      const infoM = html.match(/global = \{[\s\S]+?name: "(.+)"[\s\S]+?pic: "(.+)"[\s\S]+?\};/);
      if (!listM || !infoM) continue;
      const songs = JSON.parse(listM[1]);
      if (!Array.isArray(songs) || songs.length < 8) continue;
      const descM = html.match(/<div class="pc_specail_text pc_singer_tab_content" id="specailIntroduceWrap">([\s\S]*?)<\/div>/);
      out.push(await buildPlaylist('kg', {
        seq: seqStart + out.length,
        name: cleanText(infoM[1]),
        creator: niceName(c.nickname, '酷狗用户'),
        plays: fmtPlays(parseFloat(c.total_play_count) * 1e4),
        count: Number(c.songcount || songs.length),
        desc: cleanText(descM ? descM[1] : '') || cleanText(c.intro) || '来自酷狗音乐的推荐歌单。',
        img: infoM[2]
      }, songs.map(s => ({
        title: cleanText(s.songname),
        artist: cleanText(s.singername || ''),
        album: cleanText(s.album_name || ''),
        duration: s.duration,
        coverUrl: s.trans_param?.union_cover ? s.trans_param.union_cover.replace('{size}', SONG_COVER) : null
      }))));
      console.log(`[酷狗] ✓ ${infoM[1]}`);
    } catch (e) { console.error(`[酷狗] 歌单 ${c.specialid} 失败:${e.message}`); }
  }
  return out;
}

/* ---------------- 网易云音乐(歌单广场) ---------------- */
async function fetchWY(seqStart){
  const list = await getJSON(
    `https://music.163.com/api/playlist/list?cat=${encodeURIComponent('全部')}&order=hot&limit=35&offset=0`,
    { Referer: 'https://music.163.com/' }
  );
  /* 榜单类归排行榜,不进歌单推荐 */
  const cands = (list.playlists || []).filter(x =>
    x && x.id && x.trackCount >= SONGS_PER_PL && !/飙升|热歌|新歌|原创|榜/i.test(x.name) && !SKIP_NAME.test(x.name));
  const out = [];
  for (const t of cands){
    if (out.length >= PER_PL) break;
    try {
      const j = await getJSON(`https://music.163.com/api/playlist/detail?id=${t.id}`, { Referer: 'https://music.163.com/' });
      const r = j?.result;
      if (!r || !Array.isArray(r.tracks) || r.tracks.length < 8) continue;
      out.push(await buildPlaylist('wy', {
        seq: seqStart + out.length,
        name: cleanText(r.name),
        creator: cleanText(r.creator?.nickname || '网易云音乐'),
        plays: fmtPlays(r.playCount),
        count: Number(r.trackCount || r.tracks.length),
        desc: cleanText(r.description) || '来自网易云音乐的推荐歌单。',
        img: (r.coverImgUrl || r.picUrl || '').replace(/^http:/, 'https:')
      }, r.tracks.map(s => ({
        title: cleanText(s.name),
        artist: (s.artists || []).map(x => cleanText(x.name)).join('/'),
        album: cleanText(s.album?.name || ''),
        duration: (Number(s.duration) || 0) / 1000,
        coverUrl: s.album?.picUrl ? s.album.picUrl.replace(/^http:/, 'https:') + `?param=${SONG_COVER}y${SONG_COVER}` : null
      }))));
      console.log(`[网易] ✓ ${r.name}`);
    } catch (e) { console.error(`[网易] 歌单 ${t.id} 失败:${e.message}`); }
  }
  return out;
}

/* ---------------- 网易云音乐官方榜单(排行榜,与歌单分开) ---------------- */
const WY_CHART_PICK = ['飙升榜', '热歌榜', '新歌榜'];
async function fetchWYCharts(){
  const top = await getJSON('https://music.163.com/api/toplist', { Referer: 'https://music.163.com/' });
  const charts = [];
  for (const name of WY_CHART_PICK){
    const t = top.list.find(x => x.name === name);
    if (!t) continue;
    try {
      const j = await getJSON(`https://music.163.com/api/playlist/detail?id=${t.id}`, { Referer: 'https://music.163.com/' });
      const r = j?.result;
      if (!r || !Array.isArray(r.tracks) || r.tracks.length < 8) continue;
      const songIds = await pool(r.tracks.slice(0, SONGS_PER_PL), CONCURRENCY, s => internSong('wy', {
        title: cleanText(s.name),
        artist: (s.artists || []).map(x => cleanText(x.name)).join('/'),
        album: cleanText(s.album?.name || ''),
        duration: (Number(s.duration) || 0) / 1000,
        coverUrl: s.album?.picUrl ? s.album.picUrl.replace(/^http:/, 'https:') + `?param=${SONG_COVER}y${SONG_COVER}` : null
      }));
      charts.push({
        id: 'chart-wy-' + (charts.length + 1),
        src: 'wy',
        name: cleanText(r.name),
        creator: cleanText(r.creator?.nickname || '网易云音乐'),
        plays: fmtPlays(r.playCount),
        count: Number(r.trackCount || r.tracks.length),
        update: cleanText(t.updateFrequency || r.updateFrequency || '每日更新'),
        desc: cleanText(r.description) || `${cleanText(r.name)},${cleanText(t.updateFrequency || '每日更新')}。`,
        img: await cover((r.coverImgUrl || r.picUrl || '').replace(/^http:/, 'https:'), PL_COVER),
        songs: songIds
      });
      console.log(`[网易榜单] ✓ ${r.name}`);
    } catch (e) { console.error(`[网易榜单] ${name} 失败:${e.message}`); }
  }
  return charts;
}

/* ---------------- 咪咕音乐 ---------------- */
function mgWalkResources(o, acc){
  if (Array.isArray(o)) { o.forEach(x => mgWalkResources(x, acc)); return; }
  if (o && typeof o === 'object'){
    if (String(o.resourceType) === '2021' && o.resourceId) acc.push(o.resourceId);
    for (const k in o) mgWalkResources(o[k], acc);
  }
}
async function fetchMG(seqStart){
  const rec = await getJSON(
    'https://app.c.nf.migu.cn/pc/bmw/page-data/playlist-square-recommend/v1.0?templateVersion=2&pageNo=1',
    { Referer: 'https://m.music.migu.cn/' }
  );
  const ids = [];
  mgWalkResources(rec.data, ids);
  const out = [];
  for (const id of ids){
    if (out.length >= PER_PL) break;
    try {
      const info = await getJSON(
        `https://c.musicapp.migu.cn/MIGUM3.0/resource/playlist/v2.0?playlistId=${id}`,
        { Referer: 'https://m.music.migu.cn/' }
      );
      const meta = info?.data;
      if (!meta || SKIP_NAME.test(meta.title)) continue;
      const songs = await getJSON(
        `https://app.c.nf.migu.cn/MIGUM3.0/resource/playlist/song/v2.0?pageNo=1&pageSize=${SONGS_PER_PL}&playlistId=${id}`,
        { Referer: 'https://m.music.migu.cn/' }
      );
      const list = songs?.data?.songList;
      if (!Array.isArray(list) || list.length < 8) continue;
      out.push(await buildPlaylist('mg', {
        seq: seqStart + out.length,
        name: cleanText(meta.title),
        creator: niceName(meta.ownerName, '咪咕用户'),
        plays: fmtPlays(meta.opNumItem?.playNum),
        count: Number(meta.musicNum || songs.data.totalCount || list.length),
        desc: cleanText(meta.summary) || '来自咪咕音乐的推荐歌单。',
        img: meta.imgItem?.img
      }, list.map(s => ({
        title: cleanText(s.songName),
        artist: (s.singerList || []).map(x => cleanText(x.name)).join('/'),
        album: cleanText(s.album || ''),
        duration: s.duration,
        coverUrl: s.img1 ? 'https://d.musicapp.migu.cn' + s.img1 : null
      }))));
      console.log(`[咪咕] ✓ ${meta.title}`);
    } catch (e) { console.error(`[咪咕] 歌单 ${id} 失败:${e.message}`); }
  }
  return out;
}

/* ---------------- 原型内置演示歌曲的真实封面(可选,失败则保持渐变占位) ---------------- */
async function fetchMockCovers(){
  let html;
  try { html = readFileSync(join(HERE, 'app.html'), 'utf8'); } catch { return {}; }
  const grab = (startMarker, endMarker) => {
    const a = html.indexOf(startMarker);
    if (a < 0) return null;
    const b = html.indexOf(endMarker, a + startMarker.length);
    if (b < 0) return null;
    const src = html.slice(a + startMarker.indexOf('['), b + 1);
    try { return Function('return (' + src + ')')(); } catch { return null; }
  };
  const songs = [
    ...(grab('songs: [', '],\n  /* 4 个推荐歌单') || []),
    ...(grab('local: [', ']\n};') || [])
  ];
  const out = {};
  await pool(songs, CONCURRENCY, async s => {
    const url = await kwSongCover(s.title, s.artist);
    const uri = await cover(url, SONG_COVER);
    if (uri) out[s.id] = uri;
  });
  console.log(`[演示歌曲] 已为 ${Object.keys(out).length}/${songs.length} 首内置歌曲配好真实封面`);
  return out;
}

/* ---------------- 主流程 ---------------- */
const playlists = [];
playlists.push(...await fetchQQ(0));
playlists.push(...await fetchKW(playlists.length));
playlists.push(...await fetchKG(playlists.length));
playlists.push(...await fetchWY(playlists.length));
playlists.push(...await fetchMG(playlists.length));
if (!playlists.length){
  console.error('未获取到任何歌单,real-data.js 未更新。');
  process.exit(1);
}
const charts = await fetchWYCharts();
const mockCovers = await fetchMockCovers();

const js = '/* 真实平台推荐歌单数据 · 由 fetch-real-data.mjs 生成,请勿手改\n' +
  ` * 生成时间:${new Date().toISOString()} · ${playlists.length} 个歌单 / ${allSongs.length} 首歌曲(含封面) / ${charts.length} 个榜单\n */\n` +
  'const REAL_PLAYLISTS = ' + JSON.stringify(playlists) + ';\n\n' +
  'const REAL_SONGS = ' + JSON.stringify(allSongs) + ';\n\n' +
  'const REAL_CHARTS = ' + JSON.stringify(charts) + ';\n\n' +
  'const MOCK_COVERS = ' + JSON.stringify(mockCovers) + ';\n';
writeFileSync(join(HERE, 'real-data.js'), js);

const mb = (js.length / 1024 / 1024).toFixed(2);
const withImg = allSongs.filter(s => s.img).length;
console.log(`\n完成:real-data.js(${mb} MB,${playlists.length} 个歌单,${allSongs.length} 首歌曲,` +
  `${withImg} 首含真实封面,${coverCache.size} 张去重封面)`);
['kw', 'kg', 'tx', 'wy', 'mg'].forEach(src => {
  playlists.filter(p => p.src === src).forEach(p =>
    console.log(` · [${{ kw: '酷我', kg: '酷狗', tx: 'QQ', wy: '网易', mg: '咪咕' }[src]}] ${p.name} — ${p.creator},${p.plays}次播放,${p.songs.length} 首`));
});
