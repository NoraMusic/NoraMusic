/**
 * @name NoraMusic 洛雪测试
 * @description 使用 NoraMusic 内置原创试听音频验证启用和点播
 * @version 1.0.0
 * @author NoraMusic
 */

lx.on(lx.EVENT_NAMES.request, ({ source, action, info }) => {
  if (source !== 'kw' || action !== 'musicUrl' || info.type !== '128k' ||
      info.musicInfo.songmid !== 'nora-lx-test') {
    throw new Error('仅支持 NoraMusic 洛雪测试曲');
  }
  return new Promise((resolve) => {
    setTimeout(() => resolve('https://noramusic.invalid/lx-test/morning.wav'), 30);
  });
});

setTimeout(() => {
  lx.send(lx.EVENT_NAMES.inited, {
    sources: {
      kw: { name: 'NoraMusic 测试目录', type: 'music', actions: ['musicUrl'], qualitys: ['128k'] },
    },
  });
}, 30);
