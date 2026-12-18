/* Atlas v3 — local-first account relationship manager */
(() => {
  'use strict';

  const KEY = 'atlas.v1';
  // reduced motion: one cached query, and every element.animate() collapses to its end state
  // (the CSS @media rule can't reach WAAPI animations). onfinish/finished still fire.
  const RM = matchMedia('(prefers-reduced-motion: reduce)');
  const calm = () => RM.matches;
  // the wallet grid's column count (styles.css: 4, 6 from 560px), so its two-row cap follows it
  const WIDE = matchMedia('(min-width:560px)');
  WIDE.addEventListener?.('change', () => renderGrid());
  const _animate = Element.prototype.animate;
  Element.prototype.animate = function (k, o) {
    if (RM.matches && !(o && o.timeline)) o = typeof o === 'number' ? 0 : { ...o, duration: 0, delay: 0, endDelay: 0 };
    return _animate.call(this, k, o);
  };
  // card skins: the key colour (used for threads, tags, glow) and the gradient the card is painted with
  const SKINS = {
    '#0a84ff': ['深海', '#56c6ff 0%, #0a84ff 42%, #3b2fd0 100%'],
    '#30d158': ['青柠', '#d2f56a 0%, #30d158 48%, #0b7f6a 100%'],
    '#ff9f0a': ['落日', '#ffdf5c 0%, #ff9f0a 42%, #ff3d5a 100%'],
    '#ff375f': ['莓果', '#ff9bb8 0%, #ff375f 46%, #9e1470 100%'],
    '#bf5af2': ['极光', '#ff86dc 0%, #bf5af2 44%, #4636ee 100%'],
    '#64d2ff': ['冰川', '#9df0ff 0%, #4cc3fb 40%, #2a6cf0 100%'],
    '#ff453a': ['珊瑚', '#ffa36b 0%, #ff453a 46%, #c1185f 100%'],
    '#5e5ce6': ['靛蓝', '#9a98ff 0%, #5e5ce6 46%, #1f1b78 100%'],
    '#00c7be': ['海湾', '#8af5d6 0%, #00c7be 44%, #0a62b0 100%'],
    '#3a3a3c': ['曜石', '#76767c 0%, #3a3a3c 46%, #0d0d10 100%'],
  };
  const COLORS = Object.keys(SKINS).slice(0, 10);   // the palette; provider skins are added for login cards
  // 微信 / QQ 登录卡 (apple: only to read data older than 2.4): provider name, default key colour (with its own skin), field label and placeholder
  const LOGIN = {
    wechat: { name: '微信', color: '#07c160', field: '微信号', ph: 'wxid 或自定义微信号' },
    qq: { name: 'QQ', color: '#12b7f5', field: 'QQ 号', ph: 'QQ 号或 QQ 邮箱' },
    facebook: { name: 'Facebook', color: '#1877f2', field: 'Facebook 账号', ph: '用户名、ID、邮箱或手机号' },
    alipay: { name: '支付宝', color: '#1677ff', field: '支付宝账号', ph: '支付宝绑定的手机号或邮箱' },
    apple: { name: 'Apple 账户', short: 'Apple', color: '#1d1d1f', field: 'Apple ID', ph: 'name@icloud.com 或手机号' },
  };
  SKINS['#07c160'] = ['微信绿', '#7ee8a2 0%, #07c160 46%, #05785a 100%'];
  SKINS['#12b7f5'] = ['QQ 蓝', '#8fe3ff 0%, #12b7f5 46%, #0a6fb8 100%'];
  SKINS['#1877f2'] = ['Facebook 蓝', '#8ab8ff 0%, #1877f2 46%, #0b4fb0 100%'];
  SKINS['#1677ff'] = ['支付宝蓝', '#7fb6ff 0%, #1677ff 46%, #0a4fc4 100%'];
  SKINS['#1d1d1f'] = ['石墨', '#c9ccd3 0%, #6e7079 34%, #2c2c30 68%, #111113 100%'];
  const KINDS = ['email', 'phone', 'login'];
  // the login cards you can make (微信, QQ, Facebook); anything else that is a login reads as 微信 (as before)
  const LOGIN_PROVS = ['wechat', 'qq', 'facebook', 'alipay'];
  const provOf = i => i.provider === 'apple' || i.provider === 'qq' || i.provider === 'facebook' || i.provider === 'alipay' ? i.provider : 'wechat';
  // the login cards' group name: 微信 / QQ, or 社交账号 once there is a Facebook card
  const lgGroup = () => state.identities.some(i => i.type === 'login' && (i.provider === 'facebook' || i.provider === 'alipay')) ? '社交账号' : '微信 / QQ';
  // a Facebook value that is a phone number or numeric ID (digits, spaces, + - ( ))
  const digitsy = v => /^[+\d\s()-]+$/.test(String(v || '').trim()) && /\d/.test(String(v || ''));
  const typeName = i => i.type === 'login' ? LOGIN[provOf(i)].name : i.type === 'phone' ? '手机号' : '邮箱';
  const skin = c => `linear-gradient(145deg, ${SKINS[c] ? SKINS[c][1] : `color-mix(in srgb, ${c} 70%, #fff) 0%, ${c} 50%, color-mix(in srgb, ${c} 70%, #000) 100%`})`;
  // categories are the user's own: the ordered list lives in the synced data (state.categories, absent = these).
  // 其他 is always there and always last; it can't be renamed or deleted.
  const DEFAULT_CATS = ['社交', '购物', '支付金融', '开发', 'AI', '娱乐', '游戏', '出行', '生活', '工具', '加密', '其他'];
  const OTHER = '其他', CAT_MAX = 8, CAT_RESERVED = ['全部', '常用', '我添加的'];
  // name, domain, category, brand colour
  const PRESETS = [
    ['微信', 'weixin.qq.com', '社交', '#07c160'], ['QQ', 'qq.com', '社交', '#12b7f5'], ['微博', 'weibo.com', '社交', '#e6162d'], ['小红书', 'xiaohongshu.com', '社交', '#ff2442'],
    ['知乎', 'zhihu.com', '社交', '#0066ff'], ['抖音', 'douyin.com', '娱乐', '#fe2c55'], ['哔哩哔哩', 'bilibili.com', '娱乐', '#fb7299'], ['网易云音乐', 'music.163.com', '娱乐', '#e60026'],
    ['淘宝', 'taobao.com', '购物', '#ff5000'], ['京东', 'jd.com', '购物', '#e1251b'], ['拼多多', 'pinduoduo.com', '购物', '#e02e24'], ['闲鱼', 'goofish.com', '购物', '#ffda44'],
    ['美团', 'meituan.com', '生活', '#ffc300'], ['携程', 'ctrip.com', '出行', '#2577e3'], ['12306', '12306.cn', '出行', '#3b6fd8'], ['高德地图', 'amap.com', '出行', '#0091ff'],
    ['支付宝', 'alipay.com', '支付金融', '#1677ff'], ['百度', 'baidu.com', '工具', '#2932e1'], ['GitHub', 'github.com', '开发', '#6e40c9'], ['Gitee', 'gitee.com', '开发', '#c71d23'],
    ['Cloudflare', 'cloudflare.com', '开发', '#f38020'], ['Vercel', 'vercel.com', '开发', '#555555'], ['Google', 'google.com', '工具', '#4285f4'], ['Apple ID', 'apple.com', '工具', '#8e8e93'],
    ['Microsoft', 'microsoft.com', '工具', '#00a4ef'], ['Notion', 'notion.so', '工具', '#6b6b6b'], ['Figma', 'figma.com', '工具', '#a259ff'], ['ChatGPT', 'chatgpt.com', 'AI', '#10a37f'],
    ['Claude', 'claude.ai', 'AI', '#d97757'], ['Gemini', 'gemini.google.com', 'AI', '#4796e3'], ['DeepSeek', 'deepseek.com', 'AI', '#4d6bfe'], ['Kimi', 'kimi.com', 'AI', '#1f1f1f'],
    ['Steam', 'steampowered.com', '游戏', '#1b2838'], ['Epic Games', 'epicgames.com', '游戏', '#313131'], ['米哈游', 'mihoyo.com', '游戏', '#2aa4f4'], ['Discord', 'discord.com', '社交', '#5865f2'],
    ['Telegram', 'telegram.org', '社交', '#26a5e4'], ['X', 'x.com', '社交', '#3a3a3a'], ['Instagram', 'instagram.com', '社交', '#e1306c'], ['Netflix', 'netflix.com', '娱乐', '#e50914'],
    ['Spotify', 'spotify.com', '娱乐', '#1db954'], ['YouTube', 'youtube.com', '娱乐', '#ff0000'], ['Binance', 'binance.com', '加密', '#f0b90b'], ['OKX', 'okx.com', '加密', '#3a3a3a'],
    ['MetaMask', 'metamask.io', '加密', '#f6851b'], ['PayPal', 'paypal.com', '支付金融', '#003087'], ['Amazon', 'amazon.com', '购物', '#ff9900'],
    ['QQ 邮箱', 'mail.qq.com', '工具', '#12b7f5'], ['网易邮箱', 'mail.163.com', '工具', '#d7000f'], ['Outlook', 'outlook.com', '工具', '#0078d4'], ['iCloud', 'icloud.com', '工具', '#3693f3'],
    ['快手', 'kuaishou.com', '娱乐', '#ff4906'], ['豆瓣', 'douban.com', '社交', '#2e963d'], ['腾讯视频', 'v.qq.com', '娱乐', '#ff7f00'], ['爱奇艺', 'iqiyi.com', '娱乐', '#00be06'],
    ['优酷', 'youku.com', '娱乐', '#1ebeff'], ['QQ 音乐', 'y.qq.com', '娱乐', '#31c27c'], ['喜马拉雅', 'ximalaya.com', '娱乐', '#f86442'], ['百度网盘', 'pan.baidu.com', '工具', '#06a7ff'],
    ['阿里云盘', 'alipan.com', '工具', '#637dff'], ['夸克', 'quark.cn', '工具', '#4a5cff'], ['钉钉', 'dingtalk.com', '工具', '#3296fa'], ['飞书', 'feishu.cn', '工具', '#3370ff'],
    ['企业微信', 'work.weixin.qq.com', '工具', '#2b85e4'], ['腾讯会议', 'meeting.tencent.com', '工具', '#006eff'], ['WPS', 'wps.cn', '工具', '#e8463a'], ['饿了么', 'ele.me', '生活', '#0097ff'],
    ['大众点评', 'dianping.com', '生活', '#ff6633'], ['滴滴出行', 'didiglobal.com', '出行', '#ff7e33'], ['飞猪', 'fliggy.com', '出行', '#ffc900'], ['去哪儿', 'qunar.com', '出行', '#00bcd4'],
    ['得物', 'dewu.com', '购物', '#1a1a1a'], ['唯品会', 'vip.com', '购物', '#f10180'], ['云闪付', 'unionpay.com', '支付金融', '#e60012'], ['招商银行', 'cmbchina.com', '支付金融', '#c8152d'],
    ['腾讯云', 'cloud.tencent.com', '开发', '#006eff'], ['阿里云', 'aliyun.com', '开发', '#ff6a00'], ['Hugging Face', 'huggingface.co', '开发', '#ffb000'], ['Docker', 'docker.com', '开发', '#1d63ed'],
    ['npm', 'npmjs.com', '开发', '#cb3837'], ['Cursor', 'cursor.com', 'AI', '#2f2f2f'], ['豆包', 'doubao.com', 'AI', '#3c6cff'], ['通义', 'tongyi.aliyun.com', 'AI', '#615ced'],
    ['智谱清言', 'chatglm.cn', 'AI', '#3859ff'], ['文心一言', 'yiyan.baidu.com', 'AI', '#2932e1'], ['Perplexity', 'perplexity.ai', 'AI', '#20808d'], ['Midjourney', 'midjourney.com', 'AI', '#3a3a3a'],
    ['OpenRouter', 'openrouter.ai', 'AI', '#6467f2'], ['Poe', 'poe.com', 'AI', '#5d5cde'], ['腾讯游戏', 'game.qq.com', '游戏', '#1e7cff'], ['网易游戏', 'game.163.com', '游戏', '#d7000f'],
    ['PlayStation', 'playstation.com', '游戏', '#0070d1'], ['Xbox', 'xbox.com', '游戏', '#107c10'], ['Nintendo', 'nintendo.com', '游戏', '#e60012'], ['TikTok', 'tiktok.com', '娱乐', '#fe2c55'],
    ['Facebook', 'facebook.com', '社交', '#1877f2'], ['WhatsApp', 'whatsapp.com', '社交', '#25d366'], ['Reddit', 'reddit.com', '社交', '#ff4500'], ['LinkedIn', 'linkedin.com', '社交', '#0a66c2'],
    ['Twitch', 'twitch.tv', '娱乐', '#9146ff'], ['Slack', 'slack.com', '工具', '#4a154b'], ['Zoom', 'zoom.us', '工具', '#0b5cff'], ['Dropbox', 'dropbox.com', '工具', '#0061ff'],
    ['Canva', 'canva.com', '工具', '#00c4cc'], ['Coinbase', 'coinbase.com', '加密', '#0052ff'], ['Bybit', 'bybit.com', '加密', '#f7a600'], ['Bitget', 'bitget.com', '加密', '#00f0ff'],
    ['Uber', 'uber.com', '出行', '#2b2b2b'], ['Airbnb', 'airbnb.com', '出行', '#ff385c'], ['Booking', 'booking.com', '出行', '#003580'], ['Visa', 'visa.com', '支付金融', '#1a1f71'],
  ];
  // no built-in domain directory: search is the presets plus the App Store
  const SITES = [];
  // the ones most people have, shown first in the picker
  // apps the user typed in by hand are remembered and show up in the picker
  const isPreset = n => PRESETS.some(p => p[0].toLowerCase() === n.toLowerCase());
  // search match: name or domain contains the query, or an alias starts with it (SITES rows carry aliases at [5])
  const siteHit = (p, q) => p[0].toLowerCase().includes(q) || (p[1] || '').includes(q) || (p[5] ? (' ' + p[5]).includes(' ' + q) : false);
  const readList = k => { try { const v = JSON.parse(localStorage.getItem(k) || '[]'); return Array.isArray(v) ? v : []; } catch (e) { return []; } };
  // apps removed from 我添加的 (lowercase names); local only, not synced
  const hiddenApps = () => new Set(readList('atlas.custom.hidden').map(x => String(x).toLowerCase()));
  function myApps() {
    const saved = readList('atlas.custom'), hidden = hiddenApps();
    const out = [], seen = new Set();
    const add = t => { const k = (t[0] || '').toLowerCase(); if (!k || seen.has(k) || hidden.has(k) || isPreset(t[0])) return; seen.add(k); out.push([t[0], t[1] || '', t[2] || '其他', '', customIcon({ icon: t[4] }) || '']); };
    saved.forEach(add); (state.accounts || []).slice().reverse().forEach(a => add([a.name, a.domain, a.category, '', a.icon]));
    return out;
  }
  // adding an app (by hand or from the App Store) brings it back if it had been removed from the list
  function rememberApp(name, domain, cat, icon, unhide = true) {
    if (!name || isPreset(name)) return;
    const k = name.toLowerCase(), hidden = hiddenApps();
    if (hidden.has(k)) { if (!unhide) return; hidden.delete(k); localStorage.setItem('atlas.custom.hidden', JSON.stringify([...hidden])); }
    const saved = readList('atlas.custom').filter(t => (t[0] || '').toLowerCase() !== k);
    saved.unshift(icon ? [name, domain || '', cat || '其他', '', icon] : [name, domain || '', cat || '其他']);
    try { localStorage.setItem('atlas.custom', JSON.stringify(saved.slice(0, 80))); } catch (e) { localStorage.setItem('atlas.custom', JSON.stringify(saved.slice(0, 20))); }
  }
  function forgetApp(name) {
    const k = (name || '').toLowerCase(); if (!k) return;
    localStorage.setItem('atlas.custom', JSON.stringify(readList('atlas.custom').filter(t => (t[0] || '').toLowerCase() !== k)));
    const hidden = hiddenApps(); hidden.add(k); localStorage.setItem('atlas.custom.hidden', JSON.stringify([...hidden].slice(-300)));
  }
  const POPULAR = ['微信', 'QQ', '支付宝', '淘宝', '京东', '拼多多', '抖音', '小红书', '哔哩哔哩', '微博', '美团', '知乎', '网易云音乐', '12306', '百度网盘', 'Apple ID', 'GitHub', 'Google', 'ChatGPT', 'Steam', '豆包', 'DeepSeek', 'Telegram', 'Microsoft'];

  const $ = (s, el = document) => el.querySelector(s);
  const $$ = (s, el = document) => [...el.querySelectorAll(s)];
  const uid = () => Math.random().toString(36).slice(2, 10) + Date.now().toString(36).slice(-4);
  const esc = (s = '') => String(s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const zh = (a, b) => a.localeCompare(b, 'zh-CN');
  const DAY = 864e5;

  // ---------- categories ----------
  // in order: the saved list (or the defaults), then any category an account still uses that isn't in it
  // (renamed on another device, an older client), so nothing disappears; 其他 always last
  function catList(d = state) {
    const out = [], base = d && Array.isArray(d.categories) && d.categories.length ? d.categories : DEFAULT_CATS;
    for (const c of base) if (typeof c === 'string' && c.trim() && c !== OTHER && !out.includes(c)) out.push(c);
    const extra = new Set();
    for (const a of (d && d.accounts) || []) if (typeof a.category === 'string' && a.category && a.category !== OTHER && !out.includes(a.category)) extra.add(a.category);
    return [...out, ...[...extra].sort((a, b) => a < b ? -1 : a > b ? 1 : 0), OTHER];
  }
  // a preset / App Store / sample category that isn't in the list (deleted or renamed) becomes 其他
  const catOr = c => catList().includes(c) ? c : OTHER;
  // renames made this session, so an open form follows its category to the new name
  const catRenames = {};
  const catFollow = c => { for (let n = 0; n < 20 && catRenames[c]; n++) c = catRenames[c]; return catOr(c); };
  function catProblem(name, except = null) {
    if (!name) return '分类名不能为空';
    if ([...name].length > CAT_MAX) return `分类名最多 ${CAT_MAX} 个字`;
    if (CAT_RESERVED.includes(name)) return '这个名字不能用';
    if (catList().some(c => c !== except && c.toLowerCase() === name.toLowerCase())) return '已经有这个分类了';
    return null;
  }

  // ---------- state ----------
  let state = (() => { try { return JSON.parse(localStorage.getItem(KEY)); } catch { return null; } })();
  // 2.5 two-level hiding: account values are masked unless 默认隐藏账号 is off (or a card's eye is open);
  // labels and usernames are shown unless 隐藏用户名 is on
  const ui = { tab: 'home', cat: '全部', mask: localStorage.getItem('atlas.mask') !== '0', hideNames: localStorage.getItem('atlas.hideNames') === '1', revealed: new Set(), active: 0, kind: KINDS.includes(localStorage.getItem('atlas.kind')) ? localStorage.getItem('atlas.kind') : 'email' };
  // every item carries updatedAt; removed ids become tombstones, so two devices can merge
  const strip = o => { const { updatedAt, ...r } = o; return JSON.stringify(r); };
  let seen = new Map(), seenCats = 'null';
  const remember = () => { seen = new Map(); if (state) for (const k of ['identities', 'accounts']) for (const x of state[k]) seen.set(x.id, strip(x)); seenCats = JSON.stringify(state?.categories ?? null); };
  const save = () => {
    const now = Date.now(); state.deleted = state.deleted || {};
    const live = new Set();
    for (const k of ['identities', 'accounts']) for (const x of state[k]) {
      live.add(x.id);
      if (seen.get(x.id) !== strip(x) || !x.updatedAt) x.updatedAt = now;
      delete state.deleted[x.id];
    }
    for (const id of seen.keys()) if (!live.has(id)) state.deleted[id] = now;
    // the category list is one value with one stamp (sync takes the side that changed it last)
    if (JSON.stringify(state.categories ?? null) !== seenCats) state.categoriesAt = now;
    remember();
    if (tourOn()) return;   // 操作演示: the sandbox is never written or synced
    localStorage.setItem(KEY, JSON.stringify(state));
    Sync.schedule();
  };

  // 2.5 sample data: every sample item carries demo: true. It is only ever added next to what is there
  // (and only while there is nothing of the user's own), and 「清除示例数据」 removes exactly the marked items.
  // Older versions kept a device list of sample ids (and a whole-file flag): converted once at boot, and
  // only the listed items get the marker, never anything else.
  const DEMO_KEY = 'atlas.demoIds';
  const isDemo = x => x.demo === true;
  const demoIdSet = () => new Set([...state.identities, ...state.accounts].filter(isDemo).map(x => x.id));
  const hasDemo = () => [...state.identities, ...state.accounts].some(isDemo);
  const hasReal = (d = state) => [...d.identities, ...d.accounts].some(x => !isDemo(x));
  function adoptLegacyDemo() {
    const list = new Set(readList(DEMO_KEY)); let changed = 'demo' in state;
    for (const x of [...state.identities, ...state.accounts]) if (list.has(x.id) && !isDemo(x)) { x.demo = true; changed = true; }
    delete state.demo; if (list.size) localStorage.removeItem(DEMO_KEY);
    return changed;
  }
  // restore point: written before anything that replaces data (sample, import, wipe, restore)
  const RESTORE = 'atlas.v1.restore';
  const RESTORE_TITLE = { demo: '恢复导入示例前的数据', import: '恢复导入备份前的数据', wipe: '恢复清空前的数据', restore: '撤回刚才的恢复' };
  const readRestore = () => { try { const r = JSON.parse(localStorage.getItem(RESTORE)); return r && r.data && Array.isArray(r.data.identities) ? r : null; } catch { return null; } };
  function saveRestorePoint(why) {
    if (tourOn() || (!state.identities.length && !state.accounts.length)) return true;
    try { localStorage.setItem(RESTORE, JSON.stringify({ why, at: Date.now(), data: { identities: state.identities, accounts: state.accounts, categories: state.categories } })); return true; }
    catch { return false; }   // storage full: the undo toast is still there
  }
  function restoreData() {
    const r = readRestore(); if (!r) return;
    const keep = { identities: state.identities, accounts: state.accounts, categories: state.categories };
    snap(); state.identities = r.data.identities; state.accounts = r.data.accounts;
    // no list in the restore point = the defaults back then
    if (Array.isArray(r.data.categories)) state.categories = r.data.categories; else delete state.categories;
    try { localStorage.setItem(RESTORE, JSON.stringify({ why: 'restore', at: Date.now(), data: keep })); } catch {}
    save(); setKind(ui.kind); render(); undoToast(`已恢复 ${state.identities.length} 个身份和 ${state.accounts.length} 个网站`);
  }
  function loadDemo() {
    if (hasReal()) return toast('已有自己的数据，不能载入示例');
    if (Sync.on) return toast('开着同步时不能载入示例');
    saveRestorePoint('demo'); snap();
    const d = demo(), have = new Set([...state.identities, ...state.accounts].map(x => x.id));
    state.identities.push(...d.identities.filter(x => !have.has(x.id)).map(x => ({ ...x, demo: true })));
    state.accounts.push(...d.accounts.filter(x => !have.has(x.id)).map(x => ({ ...x, category: catOr(x.category), demo: true })));
    save(); setKind('email'); render(); undoToast('已载入示例，可在右上角「更多」里清除');
  }
  function askDemo() {
    if (hasReal()) return toast('已经有自己的数据了，不能载入示例，免得和真实数据混在一起');
    if (Sync.on) return toast('开着同步时不能载入示例');
    confirmSheet('载入示例数据？', '会加入几个虚构的邮箱、手机号和 App，都带示例标记，「清除示例数据」只会删掉它们。', '载入', loadDemo, false);
  }
  function clearDemo() {
    const d = demoIdSet(); snap();
    state.identities = state.identities.filter(i => !d.has(i.id)).map(i => bindIds(i).some(x => d.has(x)) ? setBinds({ ...i }, bindIds(i).filter(x => !d.has(x))) : i);
    state.accounts = state.accounts.filter(a => !d.has(a.id)).map(a => a.identityIds.some(x => d.has(x)) ? { ...a, identityIds: a.identityIds.filter(x => !d.has(x)) } : a);
    save(); setKind(ui.kind); render(); undoToast('已清除示例数据');
  }

  function demo() {
    const ids = [
      { id: uid(), type: 'email', value: 'me@gmail.com', label: '主力邮箱', color: COLORS[0], notes: '' },
      { id: uid(), type: 'phone', value: '+86 138 0000 1234', label: '主力手机号', color: COLORS[1], notes: '移动，已实名' },
      { id: uid(), type: 'email', value: 'shopping.fun@qq.com', label: '购物小号', color: COLORS[3], notes: '' },
      { id: uid(), type: 'email', value: 'dev@outlook.com', label: '开发专用', color: COLORS[4], notes: '' },
      { id: uid(), type: 'phone', value: '+86 170 0000 5678', label: '副卡', color: COLORS[2], notes: '', esim: true },
    ];
    ids.push({ id: uid(), type: 'login', provider: 'wechat', value: 'atlas_demo', label: '', color: LOGIN.wechat.color, notes: '', via: ids[1].id },
      { id: uid(), type: 'email', value: 'me@icloud.com', label: 'Apple ID', color: '#1d1d1f', notes: '', apple: true });
    const [g, p1, q, o, p2, wx, ap] = ids.map(i => i.id);
    const now = Date.now();
    const mk = (name, domain, category, identityIds, ago, notes = '') => ({ id: uid(), name, domain, category, identityIds, notes, createdAt: now - ago * DAY - Math.random() * 3e6 });
    return {
      identities: ids,
      accounts: [
        mk('GitHub', 'github.com', '开发', [o, p1], 0, '已开两步验证'), mk('Claude', 'claude.ai', 'AI', [g], 0),
        mk('Cloudflare', 'cloudflare.com', '开发', [o], 1), mk('ChatGPT', 'chatgpt.com', 'AI', [g], 1),
        mk('小红书', 'xiaohongshu.com', '社交', [p2, wx], 3), mk('美团', 'meituan.com', '生活', [wx], 5), mk('拼多多', 'pinduoduo.com', '购物', [wx], 7), mk('Binance', 'binance.com', '加密', [o, p1], 3, '已完成 KYC'),
        mk('淘宝', 'taobao.com', '购物', [q, p1], 9), mk('京东', 'jd.com', '购物', [q, p2], 12),
        mk('微信', 'weixin.qq.com', '社交', [p1], 30), mk('支付宝', 'alipay.com', '支付金融', [p1], 30),
        mk('哔哩哔哩', 'bilibili.com', '娱乐', [p2], 40), mk('Steam', 'steampowered.com', '游戏', [q], 60, '令牌在主力手机上'),
        mk('Apple ID', 'apple.com', '工具', [g, p1], 90), mk('Notion', 'notion.so', '工具', [g], 120), mk('网易云音乐', 'music.163.com', '娱乐', [p2], 150), mk('Spotify', 'spotify.com', '娱乐', [ap], 20),
      ],
    };
  }

  // the wallet shows one kind at a time: emails, phone numbers, or 微信 / QQ login cards
  const deck = () => state.identities.filter(i => i.type === ui.kind);
  const cur = () => deck()[ui.active];
  function setKind(k, focusId) {
    if (k !== ui.kind) { ui.kind = k; localStorage.setItem('atlas.kind', k); }
    const d = deck(); ui.active = focusId ? Math.max(0, d.findIndex(i => i.id === focusId)) : 0;
  }
  // ITU calling codes of two digits (1 and 7 are the one-digit ones; every other code has three)
  const CC2 = new Set('20 27 30 31 32 33 34 36 39 40 41 43 44 45 46 47 48 49 51 52 53 54 55 56 57 58 60 61 62 63 64 65 66 81 82 84 86 90 91 92 93 94 95 98'.split(' '));
  const callingCode = d => !d ? '' : /^[17]/.test(d) ? d[0] : CC2.has(d.slice(0, 2)) ? d.slice(0, 2) : d.slice(0, 3);
  // mainland China carrier from the number prefix. A number written with + / 00 and a code other than 86 is never
  // looked up in the mainland table (+1 310 555 1234 is "+1", not 中国联通).
  function carrier(v) {
    const t = String(v || '').trim(); let d = t.replace(/\D/g, '');
    if (/^(\+|00)/.test(t)) {
      if (t.startsWith('00')) d = d.slice(2);
      const cc = callingCode(d);
      if (!cc) return '';
      if (cc !== '86') return `+${cc}`;
      d = d.slice(2);
    } else if (/^861\d{10}$/.test(d)) d = d.slice(2);
    if (!/^1\d{10}$/.test(d)) return '';
    const p3 = d.slice(0, 3), p4 = d.slice(0, 4);
    if (/^(13[4-9]|147|148|15[0-27-9]|172|178|18[2-478]|195|197|198)$/.test(p3) && p4 !== '1349') return '中国移动';
    if (/^(13[0-2]|145|146|15[56]|16[67]|17[156]|18[56]|196)$/.test(p3)) return '中国联通';
    if (/^(133|1349|149|153|17[347]|18[019]|19[0139])$/.test(p3) || p4 === '1349') return '中国电信';
    if (p3 === '192') return '中国广电';
    return '';
  }
  // 2.8: what the card shows, the user's own pick (携号转网 etc.) first, else from the number
  const CARRIERS = ['中国移动', '中国联通', '中国电信', '中国广电'];
  const carrierOf = i => (typeof i.carrier === 'string' && i.carrier.trim()) || carrier(i.value);
  const CHIP = '<svg class="chip" viewBox="0 0 40 30" aria-hidden="true"><rect x=".5" y=".5" width="39" height="29" rx="6"/><path d="M13 .5v9M27 .5v9M13 20.5v9M27 20.5v9M.5 10h12.5c2 0 2 10 0 10H.5M39.5 10H27c-2 0-2 10 0 10h12.5M13 15h14"/></svg>';
  // an eSIM has no physical card: a quiet outlined tag stands in for the gold chip
  const ESIM = '<span class="esim" aria-label="eSIM">eSIM</span>';
  const isESim = i => i.type === 'phone' && i.esim === true;
  const idById = id => state.identities.find(i => i.id === id);
  const accById = id => state.accounts.find(a => a.id === id);
  const accountsOf = id => state.accounts.filter(a => a.identityIds.includes(id)).sort((a, b) => zh(a.name, b.name));
  // 2.5: a 微信 / QQ can be bound to several emails / phones: via (the first, what older clients read) and vias
  // (all of them, written only when there are two or more). Read as the union of both.
  const bindIds = i => { const out = []; if (i.via) out.push(i.via); for (const x of Array.isArray(i.vias) ? i.vias : []) if (x && !out.includes(x)) out.push(x); return out; };
  function setBinds(i, ids) {
    const u = [...new Set(ids.filter(x => x && x !== i.id))];
    if (u.length) i.via = u[0]; else delete i.via;
    if (u.length > 1) i.vias = u; else delete i.vias;
    return i;
  }
  // every email / phone a login card is bound to; dangling or odd references count as none
  const bindsOf = i => i.type !== 'login' ? [] : bindIds(i).map(idById).filter(v => v && (v.type === 'email' || v.type === 'phone') && v.id !== i.id);
  const viaOf = i => bindsOf(i)[0] || null;
  const boundTo = id => state.identities.filter(i => i.type === 'login' && bindsOf(i).some(v => v.id === id));
  // <migrate24> 2.4: one identity per email / phone, Apple ID is a flag on it (pure functions, mirrored in Model.swift / Model.kt)
  const normEmail = v => String(v || '').trim().toLowerCase();
  const normPhone = v => { let d = String(v || '').replace(/\D/g, ''); if (d.startsWith('0086')) d = d.slice(4); else if (d.startsWith('86') && d.length === 13) d = d.slice(2); return d; };
  // the key two identities share when they are the same thing; null = never merged
  function idKey(i) {
    const v = String(i.value || '').trim(); if (!v) return null;
    if (i.type === 'email') return 'e:' + normEmail(v);
    if (i.type === 'phone') { const d = normPhone(v); return d ? 'p:' + d : null; }
    if (i.type === 'login' && i.provider !== 'apple') {
      if (i.provider === 'qq') return 'q:' + (v.includes('@') ? normEmail(v) : v.replace(/\D/g, ''));
      if (i.provider === 'alipay') return 'z:' + (v.includes('@') ? normEmail(v) : normPhone(v));
      if (i.provider === 'facebook') return 'f:' + (v.includes('@') ? normEmail(v) : digitsy(v) ? normPhone(v) : v.toLowerCase());
      return 'w:' + v.toLowerCase();
    }
    return null;
  }
  // silent, lossless fix-ups (ids kept): an Apple login card becomes the email / phone it is, flagged
  // apple; a QQ card whose QQ is an email you already have points at that email. Returns true if anything changed.
  function autoFix24(d) {
    let changed = false;
    for (const i of d.identities) {
      if (i.type === 'login' && i.provider === 'apple') {
        i.type = String(i.value || '').includes('@') ? 'email' : 'phone';
        delete i.provider; i.apple = true; changed = true;   // `via` stays in the JSON, unused, so nothing is lost
      }
    }
    for (const i of d.identities) {
      if (i.type === 'login' && i.provider === 'qq' && !i.via && !(i.vias || []).length && String(i.value || '').includes('@')) {
        const m = d.identities.find(x => x.type === 'email' && normEmail(x.value) === normEmail(i.value));
        if (m) { i.via = m.id; changed = true; }
      }
    }
    return changed;
  }
  // groups of identities that are the same email / phone / 微信 / QQ; the first (oldest) one is kept
  function dupGroups24(d) {
    const by = new Map();
    for (const i of d.identities) { const k = idKey(i); if (!k) continue; if (!by.has(k)) by.set(k, []); by.get(k).push(i); }
    return [...by.values()].filter(g => g.length > 1);
  }
  const dupCount24 = d => dupGroups24(d).reduce((s, g) => s + g.length - 1, 0);
  // merges every group into its first identity: nothing is dropped (label, notes, flags and unknown
  // fields carry over), every account and binding is repointed. Removed ids become tombstones on save().
  function mergeDups24(d) {
    const to = new Map();
    for (const [keep, ...rest] of dupGroups24(d)) for (const o of rest) {
      to.set(o.id, keep.id);
      if (!keep.label && o.label) keep.label = o.label;
      if (o.notes && !(keep.notes || '').includes(o.notes)) keep.notes = keep.notes ? keep.notes + '\n' + o.notes : o.notes;
      if (o.apple === true) keep.apple = true;
      if (o.esim === true && keep.type === 'phone') keep.esim = true;
      { const kb = bindIds(keep), ob = bindIds(o).filter(x => x !== keep.id && !kb.includes(x)); if (ob.length) setBinds(keep, [...kb, ...ob]); }
      if (keep.demo === true && o.demo !== true) delete keep.demo;   // merged with a real one: real
      for (const [k, v] of Object.entries(o)) if (!(k in keep) && k !== 'demo') keep[k] = v;
    }
    if (!to.size) return 0;
    d.identities = d.identities.filter(i => !to.has(i.id));
    for (const i of d.identities) { const b = bindIds(i); if (b.some(x => to.has(x))) setBinds(i, b.map(x => to.get(x) || x)); }
    for (const a of d.accounts) { const out = []; for (const x of a.identityIds || []) { const y = to.get(x) || x; if (!out.includes(y)) out.push(y); } a.identityIds = out; }
    return to.size;
  }
  // </migrate24>

  const isMail = v => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v);
  // what's wrong with a value for this kind ('email' | 'phone' | 'wechat' | 'qq' | 'facebook'), or '' when it's fine
  function idValueError(k, v) {
    v = (v || '').trim();
    if (k === 'email') return isMail(v) ? '' : '邮箱地址格式不对';
    if (k === 'phone') return v.replace(/\D/g, '').length >= 5 ? '' : '手机号至少要 5 位数字';
    if (k === 'qq') return /^\d{5,12}$/.test(v.replace(/\s/g, '')) || isMail(v) ? '' : 'QQ 号是 5 到 12 位数字，或填 QQ 邮箱';
    if (k === 'alipay') return !v ? '填一下支付宝账号（手机号或邮箱）' : (v.includes('@') ? isMail(v) : digitsy(v) && v.replace(/\D/g, '').length >= 5) ? '' : '支付宝账号是手机号或邮箱';
    if (k === 'facebook') return !v ? '填一下 Facebook 用户名、ID、邮箱或手机号' : v.includes('@') && !isMail(v) ? '邮箱地址格式不对' : '';
    return v ? '' : '填一下微信号';
  }
  // the identity with this value, or a new one (reuse first: no value is ever typed in twice)
  function ensureIdentity(t) {
    const k = idKey(t), hit = k && state.identities.find(x => idKey(x) === k);
    if (hit) return hit;
    const n = { id: uid(), ...t, label: '', color: t.type === 'login' ? LOGIN[provOf(t)].color : COLORS[state.identities.length % COLORS.length], notes: '' };
    state.identities.push(n); return n;
  }
  // a QQ / Facebook whose value is an email (Facebook: or phone) you already have is bound to it, without typing it twice
  function autoBinds(provider, value) {
    const v = String(value || '').trim(), out = [];
    if ((provider === 'qq' || provider === 'facebook' || provider === 'alipay') && v.includes('@')) { const m = state.identities.find(x => x.type === 'email' && normEmail(x.value) === normEmail(v)); if (m) out.push(m.id); }
    if ((provider === 'facebook' || provider === 'alipay') && digitsy(v)) { const d = normPhone(v), m = d && state.identities.find(x => x.type === 'phone' && normPhone(x.value) === d); if (m) out.push(m.id); }
    return out;
  }
  const appleTag = i => i.apple === true && i.type !== 'login' ? `<span class="apple-tag">${ICON.apple}Apple ID</span>` : '';
  // a 微信 / QQ card's binding, shown without the full number: 尾号 1234, or ab•••@qq.com; "+1" for each more
  const tagOf = v => { if (v.type === 'phone') { const d = v.value.replace(/\D/g, ''); return d.length >= 4 ? '尾号 ' + d.slice(-4) : ''; } const [u, dm = ''] = v.value.split('@'); return u.slice(0, 2) + '•••' + (dm ? '@' + dm : ''); };
  function bindTag(i) {
    const b = bindsOf(i); if (!b.length) return '';
    const t = tagOf(b[0]); return t && b.length > 1 ? `${t} +${b.length - 1}` : t;
  }

  // the value with most of it hidden: ab•••@gmail.com, ••• •••• 1234, wx•••, •••45 (mirrors Model.kt maskValue)
  function maskValue(i) {
    const v = String(i.value || '');
    if (i.type === 'email' || (i.type === 'login' && v.includes('@'))) { const [u, d = ''] = v.split('@'); return u.slice(0, 2) + '•••' + (d ? '@' + d : ''); }
    if (i.type === 'login' && (provOf(i) === 'wechat' || (provOf(i) === 'facebook' && !digitsy(v)))) return [...v].slice(0, 2).join('') + '•••';
    if (i.type !== 'phone' && i.type !== 'login') return v.slice(0, 2) + '•••';
    const digits = v.replace(/\D/g, '');
    return digits.length > 7 ? '••• •••• ' + digits.slice(-4) : digits.length >= 4 ? '•••' + digits.slice(-2) : '••••';
  }
  const isShown = i => !ui.mask || ui.revealed.has(i.id);
  const display = i => isShown(i) ? i.value : maskValue(i);
  const maskName = s => s ? [...s].slice(0, 1).join('') + '•••' : s;
  const lbl = s => ui.hideNames ? maskName(s) : s;
  const ttl = i => i.label ? lbl(i.label) : display(i);
  const cleanDomain = d => (d || '').trim().toLowerCase().replace(/^https?:\/\//, '').replace(/^www\./, '').split(/[/?#]/)[0];
  // the account's own icon (uploaded, or from the App Store): a small square data: URL, synced with the data
  const customIcon = a => typeof a?.icon === 'string' && a.icon.length < 400000 && /^data:image\/(png|jpeg);base64,[A-Za-z0-9+/]+=*$/.test(a.icon) ? a.icon : null;
  // bundled 192px icons for every preset, so common apps are sharp and load from this site
  // the built-in app an account is: exact domain, then (byName) the name, then the longest parent
  // domain whose name also agrees, so 王者荣耀 on pvp.qq.com is not drawn as QQ
  const presetMatch = (name, domain, byName) => {
    const d = cleanDomain(domain), norm = s => (s || '').toLowerCase().replace(/\s+/g, ''), n = norm(name);
    if (d) { const p = PRESETS.find(p => p[1] === d); if (p) return p; }
    if (byName && n) { const p = PRESETS.find(p => norm(p[0]) === n); if (p) return p; }
    if (!d || !n) return null;
    return PRESETS.filter(p => d.endsWith('.' + p[1]) && n.includes(norm(p[0]))).sort((a, b) => b[1].length - a[1].length)[0] || null;
  };
  const localIcon = a => {
    const p = presetMatch(a.name, a.domain, !cleanDomain(a.domain));
    return p ? `icons/${p[1]}.png` : null;
  };
  const favSources = d => { d = cleanDomain(d); return d ? [`https://favicon.im/${d}?larger=true`, `https://${d}/apple-touch-icon.png`, `https://${d}/favicon.ico`, `https://www.google.com/s2/favicons?domain=${d}&sz=128`] : []; };
  function brand(a) {
    const d = cleanDomain(a.domain), n = (a.name || '').toLowerCase();
    const p = presetMatch(a.name, a.domain, true);
    if (p) return p[3];
    let h = 0; for (const ch of (d || n || '?')) h = (h * 31 + ch.charCodeAt(0)) >>> 0;
    return `hsl(${h % 360} 62% 48%)`;
  }

  // ---------- icons ----------
  const ICON = {
    email: '<svg viewBox="0 0 24 24"><rect x="3" y="5.5" width="18" height="13" rx="2.5"/><path d="m4 7.5 8 5.5 8-5.5"/></svg>',
    phone: '<svg viewBox="0 0 24 24"><rect x="7" y="2.5" width="10" height="19" rx="2.6"/><path d="M10.5 5h3"/></svg>',
    chev: '<svg class="chev" viewBox="0 0 9 15"><path d="M1.5 1.5 7.5 7.5l-6 6"/></svg>',
    plus: '<svg viewBox="0 0 24 24"><path d="M12 5v14M5 12h14"/></svg>',
    tick: '<svg class="tick" viewBox="0 0 24 24" style="stroke-width:2.4"><path d="m5 12.5 4.5 4.5L19 7.5"/></svg>',
    edit: '<svg viewBox="0 0 24 24"><path d="M4 20h4L19 9l-4-4L4 16v4Z"/><path d="m13.5 6.5 4 4"/></svg>',
    copy: '<svg viewBox="0 0 24 24"><rect x="8" y="8" width="12" height="12" rx="2.5"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/></svg>',
    trash: '<svg viewBox="0 0 24 24"><path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/></svg>',
    open: '<svg viewBox="0 0 24 24"><path d="M14 4h6v6M20 4l-9 9M18 14v4a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h4"/></svg>',
    x: '<svg viewBox="0 0 24 24"><path d="M6 6l12 12M18 6 6 18"/></svg>',
    eye: '<svg viewBox="0 0 24 24"><path d="M3 12s3.5-6 9-6 9 6 9 6-3.5 6-9 6-9-6-9-6Z"/><circle cx="12" cy="12" r="2.5"/></svg>',
    eyeOff: '<svg viewBox="0 0 24 24"><path d="M3 12s3.5-6 9-6 9 6 9 6-3.5 6-9 6-9-6-9-6Z"/><circle cx="12" cy="12" r="2.5"/><path d="M4 4l16 16"/></svg>',
    check: '<svg viewBox="0 0 24 24"><path d="m5 12.5 4.5 4.5L19 7.5"/></svg>',
    login: '<svg viewBox="0 0 24 24"><circle cx="8" cy="12" r="4"/><path d="M12 12h9M18 12v3M21 12v2"/></svg>',
    wechat: '<svg viewBox="0 0 24 24"><path d="M9.5 4C5.4 4 2.5 6.6 2.5 9.8c0 1.8 1 3.4 2.5 4.5l-.6 2.2 2.6-1.4c.8.2 1.6.3 2.5.3h.4"/><path d="M15.3 9.3c-3.4 0-6.1 2.3-6.1 5.1s2.7 5.1 6.1 5.1c.7 0 1.4-.1 2-.3l2.2 1.2-.5-1.9c1.5-.9 2.4-2.4 2.4-4.1 0-2.8-2.7-5.1-6.1-5.1Z"/><circle class="f" cx="7" cy="8.6" r=".9"/><circle class="f" cx="11.4" cy="8.6" r=".9"/><circle class="f" cx="13.4" cy="13.8" r=".8"/><circle class="f" cx="17.2" cy="13.8" r=".8"/></svg>',
    qq: '<svg viewBox="0 0 24 24"><path d="M12 2.8c-3.3 0-5.6 2.6-5.6 6 0 .8.1 1.5.3 2.1-1.1 1.4-2.2 3.3-2.2 5 0 .9.4 1.3 1 .9.5-.3 1-.9 1.3-1.5.3 1.2 1 2.3 1.8 3.1-1 .4-1.9 1-1.9 1.6 0 .8 1.6 1.2 3.4 1.2 1.1 0 2-.2 2.6-.5h.6c.6.3 1.5.5 2.6.5 1.8 0 3.4-.4 3.4-1.2 0-.6-.9-1.2-1.9-1.6.8-.8 1.5-1.9 1.8-3.1.3.6.8 1.2 1.3 1.5.6.4 1 0 1-.9 0-1.7-1.1-3.6-2.2-5 .2-.6.3-1.3.3-2.1 0-3.4-2.3-6-5.6-6Z"/><circle class="f" cx="10" cy="8.2" r=".9"/><circle class="f" cx="14" cy="8.2" r=".9"/><path d="M8.6 11.6c2.2 1 4.6 1 6.8 0"/></svg>',
    alipay: '<svg viewBox="0 0 24 24"><text class="f" x="12" y="18.2" text-anchor="middle" font-size="17" font-weight="800" stroke="none">支</text></svg>',
    facebook: '<svg viewBox="0 0 24 24"><path class="f" d="M13.6 21.5v-8.1h2.7l.4-3.2h-3.1V8.2c0-.9.3-1.6 1.6-1.6h1.7V3.8c-.3 0-1.3-.1-2.5-.1-2.5 0-4.1 1.5-4.1 4.2v2.3H7.5v3.2h2.8v8.1h3.3Z"/></svg>',
    apple: '<svg viewBox="0 0 24 24"><path class="f" d="M16.4 12.6c0-2.4 2-3.6 2.1-3.7-1.1-1.7-2.9-1.9-3.5-1.9-1.5-.2-2.9.9-3.7.9-.8 0-1.9-.9-3.2-.8-1.6 0-3.2 1-4 2.5-1.7 3-.4 7.4 1.2 9.8.8 1.2 1.8 2.5 3 2.4 1.2 0 1.7-.8 3.1-.8 1.5 0 1.9.8 3.2.8 1.3 0 2.1-1.2 2.9-2.4.9-1.4 1.3-2.7 1.3-2.8-.1 0-2.4-.9-2.4-4ZM14 5.3c.7-.8 1.1-1.9 1-3-.9 0-2.1.6-2.8 1.4-.6.7-1.2 1.8-1 2.9 1.1.1 2.1-.5 2.8-1.3Z"/></svg>',
  };
  const idGlyph = i => i.type === 'login' ? ICON[provOf(i)] : ICON[i.type] || ICON.login;
  const idIcon = (i, size = '') => `<span class="icon ${size}${isESim(i) ? ' esim-ic' : ''}" style="--c:${ic(i)}">${isESim(i) ? 'eSIM' : idGlyph(i)}</span>`;
  function favIcon(a, size = '') {
    const loc = customIcon(a) || localIcon(a);
    if (loc) return `<span class="icon fav full ${size}"><img alt="" loading="lazy" decoding="async" width="64" height="64" src="${loc}"></span>`;
    const src = favSources(a.domain), letter = esc((a.name || '?').trim().slice(0, 1).toUpperCase());
    const b = brand(a), style = `style="--lc1:color-mix(in srgb,${b} 78%,#fff);--lc2:${b}"`;
    if (!src.length) return `<span class="icon fav letter ${size}" ${style}>${letter}</span>`;
    return `<span class="icon fav ${size}" ${style}><img alt="" loading="lazy" decoding="async" width="64" height="64" src="${src[0]}" data-rest='${JSON.stringify(src.slice(1))}' data-letter="${letter}" onerror="AtlasFav(this)"></span>`;
  }
  window.AtlasFav = img => {
    const rest = JSON.parse(img.dataset.rest || '[]');
    if (rest.length) { img.dataset.rest = JSON.stringify(rest.slice(1)); img.src = rest[0]; return; }
    const box = img.parentElement; if (!box) return; box.classList.add('letter'); box.textContent = img.dataset.letter;
  };
  document.addEventListener('load', e => {
    const im = e.target;
    if (im.tagName === 'IMG' && im.dataset.rest !== undefined && im.naturalWidth && im.naturalWidth < 12) window.AtlasFav(im);
  }, true);
  // blurred "poster" made of the brand colours (and icons, when they load) of a set of accounts
  function poster(accs, n, cls = 'poster') {
    const list = accs.length ? accs : [];
    const tiles = [];
    for (let k = 0; k < n; k++) {
      const a = list[k % Math.max(1, list.length)];
      if (!a) { tiles.push('<b style="--pc:transparent"></b>'); continue; }
      const src = customIcon(a) || localIcon(a) || favSources(a.domain)[0];
      tiles.push(`<b style="--pc:${brand(a)};position:relative">${src && k < list.length ? `<img alt="" decoding="async" width="64" height="64" src="${src}" onerror="this.remove()" style="position:absolute;inset:18%;width:64%;height:64%;object-fit:contain">` : ''}</b>`);
    }
    return `<div class="${cls}" aria-hidden="true">${tiles.join('')}</div>`;
  }
  // 隐藏用户名 hides labels and usernames everywhere they're shown (not in the edit form)
  const hd = h => lbl(h);
  const handle = a => a.handle ? `<em class="hd">${esc(hd(a.handle))}</em>` : '';
  const caps = ids => ids.map(idById).filter(Boolean).map(i => `<span class="cap" style="--c:${ic(i)}"><i></i>${esc(i.label ? lbl(i.label) : (i.type === 'login' ? LOGIN[provOf(i)].short || LOGIN[provOf(i)].name : display(i)))}</span>`).join('');

  // ---------- toast (notification banner) ----------
  let toastTimer;
  function toast(msg, action) {
    const t = $('#toast');
    t.innerHTML = `<img class="ti" src="icon.png?v=5" alt=""><span class="tx"><span class="tn">账号星图</span><span class="tt">${esc(msg)}</span></span>${action ? `<button>${esc(action.label)}</button>` : ''}`;
    if (action) t.querySelector('button').onclick = () => { action.fn(); t.classList.remove('show'); };
    t.classList.add('show');
    clearTimeout(toastTimer); toastTimer = setTimeout(() => t.classList.remove('show'), action ? 4500 : 2200);
  }
  let undoSnap = null;
  const snap = () => { undoSnap = JSON.stringify(state); };
  const undoToast = msg => toast(msg, { label: '撤销', fn: () => { state = JSON.parse(undoSnap); save(); render(); if (sheetCtx?.kind === 'cats') catSheet(sheetCtx.back); } });

  // ---------- card backgrounds ----------
  // A card can wear a picture instead of its colour (docs/card-backgrounds.md). identity.bg = an official
  // picture (ships with the app), identity.pic = the user's own picture by content id. Both ids sync; the own
  // picture itself stays in this browser (atlas.pic.<id>) — the web never syncs pictures (the apps do on WebDAV).
  const BGS = [];   // { id, name, src } — official set; empty: no official pictures are shipped, users pick their own. Ids b1–b3 are retired, never reuse them
  const PIC_KEY = id => 'atlas.pic.' + id;
  const picUrl = id => { try { return id && localStorage.getItem(PIC_KEY(id)) || ''; } catch { return ''; } };
  const officialBg = id => BGS.find(b => b.id === id)?.src || '';
  // what a card shows: _bg is the form's preview ('' = no picture), then the own picture if it is here, then the official one
  const bgSrc = i => i._bg !== undefined ? i._bg : picUrl(i.pic) || officialBg(i.bg);
  // 2.8: everything outside the card face that comes from the card colour (glow, shadows, chips, ticks, small cards,
  // map threads, share image) follows the cover. ic(i) = the card colour for those: i.color for a card without a
  // picture; for a picture card a CSS var (--tint-<key>) that falls back to i.color and is set on <html> once the
  // picture's representative colour is known, so everything already on screen recolours without a re-render.
  // Computed once per picture (key: own picture id / official id / form preview hash), decoded off the main thread.
  const TINT = new Map(), tintJobs = new Map(), picHere = new Map();
  const hash36 = str => { let h = 2166136261; for (let k = 0; k < str.length; k++) { h ^= str.charCodeAt(k); h = Math.imul(h, 16777619); } return (h >>> 0).toString(36); };
  function tintSrc(i) {
    if (i._bg !== undefined) return i._bg ? ['u' + hash36(i._bg), i._bg] : null;
    if (i.pic && /^[0-9a-f]{32}$/.test(i.pic)) {
      let u = picHere.get(i.pic);
      if (!u) { u = picUrl(i.pic); if (u) picHere.set(i.pic, u); }   // content-addressed: a found picture never changes
      if (u) return ['p' + i.pic, u];
    }
    const o = officialBg(i.bg); if (o && /^[\w-]+$/.test(i.bg)) return ['b' + i.bg, o];
    return null;
  }
  // one colour for a picture (same recipe as Backgrounds.kt / Backgrounds.swift), from a 32×20 downscale: neutral when
  // under 30 % of the pixels are colourful (2.8.1: a few red pixels used to pull a grey photo to brown), else the
  // dominant hue (12 bins ± 1, weighted by saturation × brightness); brightness kept in 0.42–0.82
  function pictureTint(d) {
    const hsv = (r, g, b) => { const mx = Math.max(r, g, b), mn = Math.min(r, g, b), dd = mx - mn; let h = 0;
      if (dd) { h = mx === r ? ((g - b) / dd) % 6 : mx === g ? (b - r) / dd + 2 : (r - g) / dd + 4; h *= 60; if (h < 0) h += 360; }
      return [h, mx ? dd / mx : 0, mx]; };
    let nr = 0, ng = 0, nb = 0, nn = 0; const cols = [], bins = new Array(12).fill(0), n = d.length / 4;
    for (let k = 0; k < d.length; k += 4) {
      const r = d[k] / 255, g = d[k + 1] / 255, b = d[k + 2] / 255, [hu, s, v] = hsv(r, g, b);
      if (s >= .25 && v >= .2) { const bin = Math.floor(hu / 30) % 12; cols.push([r, g, b, bin, s * v]); bins[bin] += s * v; }
      else { nr += r; ng += g; nb += b; nn++; }
    }
    let h, sa, v;
    if (cols.length < .3 * n) {
      if (!nn) return null;
      [h, sa, v] = hsv(nr / nn, ng / nn, nb / nn); sa = Math.min(sa, .12);
    } else {
      const sc = i => bins[(i + 11) % 12] + bins[i] + bins[(i + 1) % 12];
      let top = 0; for (let i = 1; i < 12; i++) if (sc(i) > sc(top)) top = i;
      let sr = 0, sg = 0, sb = 0, sw = 0;
      for (const c of cols) if (Math.min(Math.abs(c[3] - top), 12 - Math.abs(c[3] - top)) <= 1) { sr += c[0] * c[4]; sg += c[1] * c[4]; sb += c[2] * c[4]; sw += c[4]; }
      if (!sw) return null;
      [h, sa, v] = hsv(sr / sw, sg / sw, sb / sw); sa = Math.min(.85, sa * 1.25 + .05);
    }
    v = Math.min(.82, Math.max(.42, v));
    const c = v * sa, x = c * (1 - Math.abs((h / 60) % 2 - 1)), m = v - c;
    const [R, G, B] = h < 60 ? [c, x, 0] : h < 120 ? [x, c, 0] : h < 180 ? [0, c, x] : h < 240 ? [0, x, c] : h < 300 ? [x, 0, c] : [c, 0, x];
    return '#' + [R, G, B].map(t => Math.round((t + m) * 255).toString(16).padStart(2, '0')).join('');
  }
  async function computeTint(src) {
    const blob = src.startsWith('data:') ? new Blob([Uint8Array.from(atob(src.split(',')[1]), c => c.charCodeAt(0))], { type: 'image/jpeg' }) : await (await fetch(src)).blob();
    let bmp;
    try { bmp = await createImageBitmap(blob, { resizeWidth: 32, resizeHeight: 20, resizeQuality: 'medium' }); }
    catch { bmp = await createImageBitmap(blob); }   // older engines without the resize options
    const c = document.createElement('canvas'); c.width = 32; c.height = 20;
    const g = c.getContext('2d', { willReadFrequently: true }); g.drawImage(bmp, 0, 0, 32, 20); bmp.close?.();
    return pictureTint(g.getImageData(0, 0, 32, 20).data);
  }
  // resolves to the picture's tint (hex), or null when the card has no picture / it can't be read
  function tintOf(i) {
    const s = tintSrc(i); if (!s) return Promise.resolve(null);
    const [key, src] = s;
    if (TINT.has(key)) return Promise.resolve(TINT.get(key));
    if (!tintJobs.has(key)) tintJobs.set(key, computeTint(src).then(hx => {
      if (hx) { TINT.set(key, hx); document.documentElement.style.setProperty('--tint-' + key, hx); }
      return hx;
    }).catch(() => null));
    return tintJobs.get(key);
  }
  const ic = i => { const s = tintSrc(i); if (!s) return i.color; if (TINT.has(s[0])) return TINT.get(s[0]); tintOf(i); return `var(--tint-${s[0]}, ${i.color})`; };
  const tintHex = async i => (await tintOf(i)) || i.color;   // a real hex, for canvas drawing
  const picId = async url => [...new Uint8Array(await crypto.subtle.digest('SHA-256', Uint8Array.from(atob(url.split(',')[1]), c => c.charCodeAt(0))))].map(x => x.toString(16).padStart(2, '0')).join('').slice(0, 32);
  // any image → a center-cropped card-shaped JPEG (credit-card ratio), small enough for localStorage
  async function makeBg(blob) {
    let img;
    try { img = await createImageBitmap(blob); }
    catch { img = await new Promise((ok, no) => { const u = URL.createObjectURL(blob), im = new Image(); im.onload = () => { URL.revokeObjectURL(u); ok(im); }; im.onerror = () => { URL.revokeObjectURL(u); no(); }; im.src = u; }); }
    const w = img.width, h = img.height; if (!w || !h) throw 0;
    const R = 1.586, W = 900, H = Math.round(W / R);
    let sw = w, sh = w / R; if (sh > h) { sh = h; sw = h * R; }
    const c = document.createElement('canvas'); c.width = W; c.height = H;
    const g = c.getContext('2d'); g.imageSmoothingQuality = 'high';
    g.drawImage(img, (w - sw) / 2, (h - sh) / 2, sw, sh, 0, 0, W, H);
    img.close?.();
    return c.toDataURL('image/jpeg', 0.82);
  }

  // ---------- wallet card ----------
  function walletCard(i, extra = '') {
    const accs = accountsOf(i.id), n = accs.length;
    const stack = accs.slice(0, 4).map(a => favIcon(a)).join('');
    const sim = i.type === 'phone', car = sim ? carrierOf(i) : '', carShort = car.startsWith('中国') ? car.slice(2) : car;
    const lg = i.type === 'login', via = lg ? viaOf(i) : null;
    const kind = lg ? `${idGlyph(i)}${esc(LOGIN[provOf(i)].name)}${i.label ? `<small class="wc-lbl">${esc(lbl(i.label))}</small>` : ''}`
      : `${sim ? (isESim(i) ? ESIM : CHIP) : ICON.email}${esc(i.label ? lbl(i.label) : (sim ? '手机号' : '邮箱'))}${i.apple === true ? `<span class="wc-apple" aria-label="Apple ID">${ICON.apple}</span>` : ''}`;
    const nb = lg ? bindsOf(i).length : 0;
    const note = lg ? (via ? `绑定 ${ttl(via)}${nb > 1 ? ` 等 ${nb} 个` : ''}` : i.notes || LOGIN[provOf(i)].name)
      : [i.apple === true ? 'Apple ID' : '', sim ? [car && !(i.notes || '').includes(carShort) ? car : '', i.notes].filter(Boolean).join(' · ') || (i.apple === true ? '' : '手机号') : i.notes || (i.apple === true ? '' : '邮箱')].filter(Boolean).join(' · ');
    const bg = bgSrc(i);
    return `<button class="wcard ${sim ? 'sim' : ''}${lg ? ' login lg-' + provOf(i) : ''}${bg ? ' has-bg' : ''}" ${extra} data-identity="${i.id}" style="--c:${ic(i)};--g:${skin(i.color)}">
      ${bg ? `<img class="wc-bg" src="${esc(bg)}" alt="" decoding="async">` : poster(accs.slice().sort((a, b) => b.createdAt - a.createdAt), 9)}
      <span class="sheen"></span>
      <span class="wc-top"><span class="wc-kind">${kind}</span>
        <span class="wc-count"><b>${n}</b><small>个网站与 App</small></span></span>
      <span class="wc-value"><span class="wc-v">${esc(extra.includes('data-reveal') ? i.value : display(i))}</span>${ui.mask && !extra.includes('data-reveal') ? `<span class="wc-eye" role="button" tabindex="0" data-eye="${i.id}" aria-label="${ui.revealed.has(i.id) ? '隐藏' : '显示'}">${ui.revealed.has(i.id) ? ICON.eyeOff : ICON.eye}</span>` : ''}</span>
      <span class="wc-foot"><span class="wc-note">${esc(note)}</span>
        <span class="stack">${n > 4 ? `<span class="more">+${n - 4}</span>` : ''}${stack}</span></span>
    </button>`;
  }
  // order the stack so the first app sits on top (row-reverse)
  const fixStack = root => $$('.stack', root).forEach(s => { const els = [...s.children]; const more = els.find(e => e.classList.contains('more')); const icons = els.filter(e => e !== more); s.innerHTML = ''; if (more) s.append(more); icons.reverse().forEach(e => s.append(e)); });

  // ---------- render ----------
  function renderSummary() {
    const cnt = t => state.identities.filter(i => i.type === t).length, e = cnt('email'), p = cnt('phone'), l = cnt('login'), a = state.accounts.length;
    $('#summary').textContent = state.identities.length || a ? `${e} 个邮箱、${p} 个手机号${l ? `、${l} 个${lgGroup()}` : ''}，关联着 ${a} 个网站与 App` : '先添加一个邮箱或手机号';
    $('#sitesSummary').textContent = a ? `共 ${a} 个` : '';
    document.body.classList.toggle('is-empty', !state.identities.length && !a);
    const demoOn = hasDemo();
    // 载入示例 only while there is nothing of the user's own (and no sync): sample data never mixes with real data
    const demoBtn = $('#menu [data-act="demo"]'); if (demoBtn) demoBtn.hidden = Sync.on || demoOn || hasReal() || tourOn();
    const r = readRestore(), rb = $('#menu [data-act="restore"]');
    if (rb) { rb.hidden = !r || tourOn(); if (r) { rb.querySelector('span').firstChild.textContent = RESTORE_TITLE[r.why] || '恢复数据'; rb.querySelector('small').textContent = new Date(r.at).toLocaleString('zh-CN', { month: 'numeric', day: 'numeric', hour: '2-digit', minute: '2-digit' }); } }
    const clearBtn = $('#menu [data-act="demoClear"]'); if (clearBtn) clearBtn.hidden = !demoOn;
  }

  function renderWallet() {
    const w = $('#wallet');
    const d = deck(), word = { email: '邮箱', phone: '手机号', login: lgGroup() === '微信 / QQ' ? '微信、QQ 或支付宝' : '微信、QQ、Facebook 或支付宝' }[ui.kind];
    renderSeg();
    w.innerHTML = d.map(i => walletCard(i)).join('') +
      (state.identities.length ? `<button class="wcard ghost ${ui.kind === 'phone' ? 'sim' : ''}" data-new="identity" data-type="${ui.kind}"><div>${ICON.plus}添加${word}</div></button>`
        : `<button class="wcard ghost first" data-new="identity"><img src="icon.png?v=5" alt=""><b>从一个邮箱或手机号开始</b><span>每张卡片记着它注册、绑定过的网站与 App</span><em>${ICON.plus}添加</em></button>`);
    fixStack(w);
    $('#dots').innerHTML = [...d, 0].map((_, k) => `<i class="${k === ui.active ? 'on' : ''}"></i>`).join('');
    ui.active = Math.min(ui.active, d.length);
    if (geo) geo.ok = false;
    if (ui.tab === 'home') measureCards();
    requestAnimationFrame(() => {
      if (ui.tab !== 'home') return;
      const cards = $$('.wcard', w), c = cards[ui.active];
      if (c) w.scrollLeft = cardX(w, c);
      coverflow();
    });
  }

  function renderSeg() {
    const s = $('#kindSeg'), n = KINDS.map(t => state.identities.filter(i => i.type === t).length);
    s.hidden = !state.identities.length;
    s.style.setProperty('--k', KINDS.indexOf(ui.kind));
    if (s.querySelector('.thumb')) {   // update in place so the thumb slides instead of jumping
      $$('button', s).forEach(btn => btn.classList.toggle('on', btn.dataset.kind === ui.kind));
      $$('b', s).forEach((b, k) => b.textContent = n[k]); return;
    }
    const names = { email: [ICON.email, '邮箱'], phone: [ICON.phone, '手机号'], login: [ICON.wechat, lgGroup().replace(/ /g, '')] };
    s.innerHTML = '<span class="thumb"></span>' + KINDS.map((t, k) => `<button data-kind="${t}" class="${ui.kind === t ? 'on' : ''}">${names[t][0]}${names[t][1]}<b>${n[k]}</b></button>`).join('');
  }
  function switchKind(k) {
    if (k === ui.kind) return;
    const w = $('#wallet'), dir = KINDS.indexOf(k) > KINDS.indexOf(ui.kind) ? 1 : -1;
    setKind(k); renderWallet(); onActiveChange();
    const th = $('#kindSeg .thumb'); if (th && !calm()) th.animate([{ scale: '1 1' }, { scale: '1.12 .92', offset: .4 }, { scale: '1 1' }], { duration: 420, easing: 'cubic-bezier(.32,.72,0,1)' });
    // animate the cards, not the wallet: a transform on the wallet would change the cards' offsetParent
    $$('.wcard', w).forEach((c, k) => c.animate([{ translate: `${dir * 50}px 0`, opacity: 0 }, { translate: '0 0', opacity: 1 }], { duration: 520, delay: k * 50, easing: 'cubic-bezier(.32,.72,0,1)', fill: 'backwards' }));
  }
  const cardX = (w, c) => c.offsetLeft - w.offsetLeft - (w.clientWidth - c.offsetWidth) / 2;
  function centerCard(w, c) { w.scrollTo({ left: cardX(w, c), behavior: 'smooth' }); }
  // Coverflow runs once per frame while the wallet scrolls. Card geometry is measured once per
  // render/resize (geo), so a frame only reads scrollLeft and then writes transforms: no layout
  // thrash, and nothing is written to a card whose pose didn't change.
  let rafCF = 0, geo = null, moving = false, settleT = 0, gridStale = false, cfAnims = [];
  // Where the browser has scroll-driven animations (Chrome/Edge/Android 115+, Safari 26+), each card's pose is a
  // WAAPI animation on a ScrollTimeline of the wallet: rotation, scale, opacity and sheen are then interpolated by
  // the compositor at the display's refresh rate and no JS runs per frame. Elsewhere coverflow() writes the same
  // poses from a rAF. The pose is piecewise linear in scrollLeft, so keyframes at d = +1.6, 0, -1.6 are exact.
  const SCROLL_TL = typeof ScrollTimeline === 'function';
  const pose = d => {
    const ad = Math.min(1.6, Math.abs(d));
    return { t: `perspective(1100px) rotateY(${(Math.max(-1.6, Math.min(1.6, d)) * -16).toFixed(3)}deg) scale(${(1 - ad * .12).toFixed(4)})`, o: (1 - ad * .35).toFixed(4), s: `translateX(${(-60 + d * -120).toFixed(2)}%)` };
  };
  function measureCards() {
    const w = $('#wallet');
    if (ui.tab !== 'home') return (geo = null);
    const cards = $$('.wcard', w), base = w.offsetLeft + w.clientWidth / 2, max = w.scrollWidth - w.clientWidth;
    const next = cards.map(c => ({ c, sheen: c.querySelector('.sheen'), mid: c.offsetLeft + c.offsetWidth / 2 - base, wd: c.offsetWidth || 1, t: '', o: '', s: '' }));
    const same = geo && geo.max === max && geo.length === next.length && geo.every((g, k) => g.c === next[k].c && g.mid === next[k].mid && g.wd === next[k].wd);
    if (same && (geo.tl || !SCROLL_TL)) return;
    geo = next; geo.max = max; geo.tl = false;
    cfAnims.forEach(a => a.cancel()); cfAnims = [];
    if (!SCROLL_TL || max <= 0) return;
    const tl = new ScrollTimeline({ source: w, axis: 'x' });
    const opts = { timeline: tl, fill: 'both', easing: 'linear' };
    for (const g of geo) {
      const xs = [0, max, ...[1.6, 0, -1.6].map(d => g.mid - d * g.wd).filter(x => x > 0 && x < max)].sort((a, b) => a - b);
      const ps = xs.map(x => [x / max, pose((g.mid - x) / g.wd)]);
      g.c.style.transform = ''; g.c.style.opacity = '';
      cfAnims.push(g.c.animate(ps.map(([offset, p]) => ({ offset, transform: p.t, opacity: p.o })), opts));
      if (g.sheen) { g.sheen.style.transform = ''; cfAnims.push(g.sheen.animate([ps[0], ps[ps.length - 1]].map(([offset, p]) => ({ offset, transform: p.s })), opts)); }
    }
    geo.tl = true;
  }
  function coverflow() {
    rafCF = 0;
    if (ui.tab !== 'home') return;
    if (!geo || !geo.ok) { measureCards(); if (!geo) return; geo.ok = true; }
    const x = $('#wallet').scrollLeft;
    let best = 0, bestD = 1e9;
    for (let k = 0; k < geo.length; k++) {
      const g = geo[k], d = (g.mid - x) / g.wd;
      if (!geo.tl) {   // fallback: same pose, written only when it changed
        const p = pose(d);
        if (p.t !== g.t) g.c.style.transform = g.t = p.t;
        if (p.o !== g.o) g.c.style.opacity = g.o = p.o;
        if (g.sheen && p.s !== g.s) g.sheen.style.transform = g.s = p.s;
      }
      if (Math.abs(d) < bestD) { bestD = Math.abs(d); best = k; }
    }
    if (best !== ui.active) { ui.active = best; onActiveChange(moving); }
  }
  function onActiveChange(deferGrid = false) {
    $$('#dots i').forEach((d, k) => d.classList.toggle('on', k === ui.active));
    const i = cur();
    animateGlow(i ? ic(i) : '#3a3a3c');
    // rebuilding the icon grid mid-swipe costs a long frame; do it once the wallet comes to rest
    if (deferGrid) gridStale = true; else { gridStale = false; renderGrid(); }
  }
  function walletSettled() {
    clearTimeout(settleT); if (!moving) return;
    moving = false; $('#wallet').classList.remove('moving');
    if (gridStale) { gridStale = false; renderGrid(); }
  }
  let glowColor = null;
  function animateGlow(col) {
    const g = $('#glow');
    if (glowColor === col) return; glowColor = col;
    // --accent lives on the glow (its only user): setting it on <html> restyled the whole page
    g.style.setProperty('--accent', col);
    g.animate([{ opacity: .35 }, { opacity: .75 }], { duration: 600, easing: 'ease-out' });
  }

  function renderGrid() {
    const i = cur();
    const g = $('#grid');
    // on the dashed 「添加…」 card (with cards of this kind before it) there is no card to show Apps for: a quiet
    // line instead of jumping to every App. The empty wallet (only the start card) keeps the full grid.
    const ghost = !i && deck().length > 0, blk = g.closest('.block');
    if (ghost !== blk.classList.contains('ghost')) {
      blk.classList.toggle('ghost', ghost);
      if (ui.tab === 'home' && !calm()) (ghost ? [$('#gridHint')] : [$('.block-head', blk), $('.panel', blk)]).forEach(el => el.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 360, easing: 'ease-out' }));
    }
    if (ghost) { g.innerHTML = ''; return; }
    $('#gridTitle').textContent = i ? `${ttl(i)}` : '全部网站与 App';
    $('#gridSub').textContent = i ? `${i.type === 'login' ? '用它登录的' : '用它注册或绑定的'} ${accountsOf(i.id).length} 个网站与 App` : '';
    const list = i ? accountsOf(i.id) : state.accounts.slice().sort((a, b) => zh(a.name, b.name));
    // FLIP: remember where each icon was
    const before = {}, live = ui.tab === 'home';
    if (live) $$('.app[data-account]', g).forEach(el => before[el.dataset.account] = el.getBoundingClientRect());
    // at most two rows (4 columns, 6 on wide screens): past that, one row-slot less plus a 「+N 全部」 tile
    const cap = 2 * (WIDE.matches ? 6 : 4);
    const more = list.length > cap ? list.length - (cap - 1) : 0;
    const shown = more ? list.slice(0, cap - 1) : list;
    g.innerHTML = shown.map(a => `<button class="app" data-account="${a.id}">${favIcon(a)}<span>${esc(a.handle ? hd(a.handle) : a.name)}</span></button>`).join('') +
      (more ? `<button class="app add" data-identity="${i ? i.id : ''}"><span class="icon more">+${more}</span><span>全部</span></button>` : i && list.length < cap ? `<button class="app add" data-new="account" data-preset="${i.id}"><span class="icon">${ICON.plus}</span><span>添加</span></button>` : '') +
      (!list.length && !i ? '<div class="grid-empty">还没有网站，从右上角的 + 开始。</div>' : '');
    if (!live) return;
    let k = 0;
    const els = $$('.app', g), after = els.map(el => before[el.dataset.account] ? el.getBoundingClientRect() : null);   // all reads first
    els.forEach((el, n) => {
      const r0 = before[el.dataset.account];
      if (r0) {
        const r1 = after[n], dx = r0.left - r1.left, dy = r0.top - r1.top;
        if (dx || dy) el.animate([{ transform: `translate(${dx}px,${dy}px)` }, { transform: 'none' }], { duration: 520, easing: 'cubic-bezier(.32,.72,0,1)' });
      } else {
        el.animate([{ opacity: 0, transform: 'scale(.4)' }, { opacity: 1, transform: 'none' }], { duration: 480, delay: Math.min(k++, 12) * 22, easing: 'cubic-bezier(.34,1.45,.64,1)', fill: 'backwards' });
      }
    });
  }

  function dayLabel(t) {
    const d0 = new Date(); d0.setHours(0, 0, 0, 0);
    const d = new Date(t); d.setHours(0, 0, 0, 0);
    const diff = Math.round((d0 - d) / DAY);
    if (diff === 0) return ['', '今天', true];
    if (diff === 1) return ['', '昨天', true];
    return [`${d.getMonth() + 1}月`, String(d.getDate()), false];
  }
  function reel(a, meta = '') {
    return `<button class="reel" data-account="${a.id}">
      ${poster([a], 1, 'blur')}${favIcon(a)}
      <span class="reel-main"><span class="reel-title">${esc(a.name)}${handle(a)}</span><span class="caps">${caps(a.identityIds) || '<span class="cap dim">未关联</span>'}</span></span>
      ${meta ? `<span class="reel-meta">${meta}</span>` : ICON.chev}
    </button>`;
  }
  function renderTimeline() {
    const t = $('#timeline');
    const list = state.accounts.slice().sort((a, b) => (b.createdAt || 0) - (a.createdAt || 0)).slice(0, 5);
    if (!list.length) { t.innerHTML = '<div class="grid-empty">添加的网站会按时间出现在这里。</div>'; return; }
    const groups = [];
    list.forEach(a => { const key = new Date(a.createdAt).toDateString(); const g = groups.find(g => g.key === key); g ? g.items.push(a) : groups.push({ key, t: a.createdAt, items: [a] }); });
    t.innerHTML = groups.map(g => { const [m, d, today] = dayLabel(g.t); return `<div class="day"><div class="day-date ${today ? 'today' : ''}"><small>${m}</small><b>${d}</b></div><div class="day-items">${g.items.map(a => reel(a, a.category)).join('')}</div></div>`; }).join('');
  }

  function renderSites() {
    const v = $('#siteList');
    if (!state.accounts.length) {
      // no identity yet: nothing to pick in the picker, so the identity comes first
      v.innerHTML = state.identities.length
        ? `<div class="empty"><h3>还没有网站</h3><p>记下一个网站或 App，选上它用的是哪个邮箱、哪个手机号。</p><button class="btn-filled" data-new="account">添加网站或 App</button></div>`
        : `<div class="empty"><h3>还没有网站</h3><p>先添加一个邮箱或手机号，再记下用它注册的网站与 App。</p><button class="btn-filled" data-new="identity" data-type="${ui.kind}">添加身份</button><button class="btn-link" data-new="account">添加网站或 App</button></div>`;
      $('#filters').innerHTML = ''; return;
    }
    const counts = {};
    state.accounts.forEach(a => counts[a.category] = (counts[a.category] || 0) + 1);
    const cats = catList().filter(c => counts[c]);
    if (ui.cat !== '全部' && !counts[ui.cat]) ui.cat = '全部';
    $('#filters').innerHTML = ['全部', ...cats].map(c => `<button class="${c === ui.cat ? 'active' : ''}" data-cat="${c}">${c}</button>`).join('');
    const shown = ui.cat === '全部' ? cats : [ui.cat];
    v.innerHTML = shown.map(c => {
      const list = state.accounts.filter(a => a.category === c).sort((a, b) => zh(a.name, b.name));
      return `<div class="cat-title">${c}<small>${list.length}</small></div><div class="cat-list">${list.map(a => reel(a)).join('')}</div>`;
    }).join('');
    $$('#siteList .reel').forEach((el, k) => el.animate([{ opacity: 0, transform: 'translateY(10px)' }, { opacity: 1, transform: 'none' }], { duration: 420, delay: Math.min(k, 10) * 25, easing: 'cubic-bezier(.32,.72,0,1)', fill: 'backwards' }));
  }

  let dataVer = 0;   // bumps on every full render; the map rebuilds only when this (or its width) changed
  function render() {
    dataVer++;
    renderSummary(); renderWallet(); renderGrid(); renderTimeline(); renderSites();
    $('#menu [data-act="mask"] small').textContent = ui.mask ? '开' : '关';
    $('#menu [data-act="hideNames"] small').textContent = ui.hideNames ? '开' : '关';
    if (ui.tab === 'graph') Graph.rebuild(); else Graph.prebuild();
  }

  // ---------- appearance ----------
  function setTheme(t, from) {
    const root = document.documentElement;
    const apply = () => { if (t === 'light') root.dataset.theme = 'light'; else delete root.dataset.theme; localStorage.setItem('atlas.theme', t); paintTheme(); };
    // new theme spreads out as a circle from the button that was tapped
    if (from && document.startViewTransition && !calm()) {
      const r = from.getBoundingClientRect(), x = r.left + r.width / 2, y = r.top + r.height / 2;
      const R = Math.hypot(Math.max(x, innerWidth - x), Math.max(y, innerHeight - y));
      const vt = document.startViewTransition(apply);
      vt.ready.then(() => root.animate({ clipPath: [`circle(0px at ${x}px ${y}px)`, `circle(${R}px at ${x}px ${y}px)`] }, { duration: 620, easing: 'cubic-bezier(.65,0,.35,1)', pseudoElement: '::view-transition-new(root)' })).catch(() => {});
      return;
    }
    root.classList.add('theming'); apply();
    setTimeout(() => root.classList.remove('theming'), 450);
  }
  // small tactile motion for the round top buttons
  const MOTION = {
    addBtn: [[{ transform: 'none' }, { transform: 'rotate(90deg) scale(.72)', offset: .45 }, { transform: 'rotate(180deg)' }], 560],
    openSearch: [[{ transform: 'none' }, { transform: 'rotate(-20deg) scale(1.2) translate(-1px,-1px)', offset: .4 }, { transform: 'none' }], 560],
    themeBtn: [[{ transform: 'none' }, { transform: 'scale(.8)', offset: .35 }, { transform: 'none' }], 520]
  };
  function tapFx(b) {
    if (calm()) return;
    // same ring as before, started with WAAPI on ::after instead of class + forced reflow (void offsetWidth)
    const rc = document.documentElement.dataset.theme === 'light' ? '0,122,255' : '255,255,255', ra = rc[0] === '0' ? .3 : .45;
    b.animate([{ opacity: .9, boxShadow: `0 0 0 0 rgba(${rc},${ra})` }, { opacity: 0, boxShadow: `0 0 0 11px rgba(${rc},0)` }], { duration: 600, easing: 'cubic-bezier(.2,.8,.3,1)', pseudoElement: '::after' });
    const m = MOTION[b.id], ease = 'cubic-bezier(.34,1.45,.64,1)';
    if (m) (b.id === 'themeBtn' ? b : b.querySelector('svg')).animate(m[0], { duration: m[1], easing: ease });
    if (b.id === 'menuBtn') b.querySelectorAll('circle').forEach((c, k) => c.animate([{ transform: 'none' }, { transform: 'translateY(-3.5px)', offset: .4 }, { transform: 'none' }], { duration: 420, delay: k * 60, easing: ease }));
  }
  // inside the iOS app shell (ios/main.swift) the page talks to native for the status bar and file export
  const native = window.webkit?.messageHandlers?.atlas || null;
  function paintTheme() {
    const light = document.documentElement.dataset.theme === 'light';
    $('meta[name="theme-color"]').content = light ? '#f2f2f7' : '#000000';
    const b = $('#themeBtn'); if (b) b.setAttribute('aria-label', light ? '切换到深色' : '切换到浅色');
    native?.postMessage({ theme: light ? 'light' : 'dark' });
  }

  // ---------- tabs ----------
  const TABS = ['home', 'sites', 'graph'];
  function setTab(tab) {
    if (tab === ui.tab) { scrollTo({ top: 0, behavior: 'smooth' }); return; }
    const from = TABS.indexOf(ui.tab); ui.tab = tab;
    const idx = TABS.indexOf(tab), th = $('#tabThumb');
    $$('#tabbar button').forEach((b, k) => b.classList.toggle('active', k === idx));
    th.style.transform = `translateX(${idx * 100}%)`;
    if (!calm()) th.animate([{ scale: '1 1' }, { scale: `${1 + .16 * Math.abs(idx - from)} 1.14`, offset: .35 }, { scale: '.97 .96', offset: .7 }, { scale: '1 1' }], { duration: 620, easing: 'cubic-bezier(.32,.72,0,1)' });
    // the old view stays on screen for a moment, fixed where it was, and slides / fades out the other way while
    // the new one comes in (compositor-only: transform + opacity; skipped with reduced motion)
    const out = $('.view.active');
    $$('.view.leaving').forEach(v => { v.classList.remove('leaving', 'to-l', 'to-r'); delete v.dataset.leave; v.style.top = v.style.left = v.style.width = v.style.height = ''; });
    if (out && !calm()) {
      const r = out.getBoundingClientRect(), st = out.style;
      st.top = r.top + 'px'; st.left = r.left + 'px'; st.width = r.width + 'px'; st.height = Math.max(0, innerHeight - r.top) + 'px';
      out.classList.add('leaving', idx > from ? 'to-l' : 'to-r');
      const tok = out.dataset.leave = String(Date.now() + Math.random());
      const done = e => {
        if (e && e.target !== out) return;   // animationend bubbles up from the cards inside
        out.removeEventListener('animationend', done);
        if (out.dataset.leave !== tok || out.classList.contains('active')) return;
        out.classList.remove('leaving', 'to-l', 'to-r'); st.top = st.left = st.width = st.height = '';
      };
      out.addEventListener('animationend', done); setTimeout(done, 400);
    }
    $$('.view').forEach(v => { const on = v.dataset.view === tab; v.classList.toggle('active', on); v.classList.toggle('from-r', on && idx > from); v.classList.toggle('from-l', on && idx < from); });
    $('#topTitle').textContent = { home: '账号', sites: '网站与 App', graph: '关系图' }[tab];
    scrollTo(0, 0);
    // first paint of the tab change goes out before the map is (re)built, so the two never share a frame
    if (tab === 'graph') requestAnimationFrame(() => { if (ui.tab === 'graph') Graph.start(); }); else Graph.stop();
    if (tab === 'home') { if (geo) geo.ok = false; if (!rafCF) rafCF = requestAnimationFrame(coverflow); if (gridStale) { gridStale = false; renderGrid(); } }
  }

  // ---------- sheet ----------
  const sheet = $('#sheet'), inner = $('#sheetInner');
  let sheetCtx = null;
  function openSheet(html, ctx = null) {
    const wasOpen = sheet.classList.contains('open');
    sheetCtx = ctx;
    inner.innerHTML = html;
    fixStack(inner);
    inner.classList.add('enter'); clearTimeout(inner._en); inner._en = setTimeout(() => inner.classList.remove('enter'), 700);
    if (wasOpen) {
      inner.animate([{ opacity: 0, transform: 'translateX(18px)' }, { opacity: 1, transform: 'none' }], { duration: 320, easing: 'cubic-bezier(.32,.72,0,1)' });
    } else {
      sheet.style.transform = '';
      requestAnimationFrame(() => { sheet.classList.add('open'); $('#scrim').classList.add('show'); });
    }
    lockScroll(true);
  }
  // freeze the page under a sheet so iOS can't rubber-band it out of place
  let lockY = null;
  function lockScroll(on) {
    const b = document.body;
    if (on && lockY === null) { lockY = scrollY; Object.assign(b.style, { position: 'fixed', top: -lockY + 'px', left: '0', right: '0', overflow: 'hidden' }); }
    else if (!on && lockY !== null) { Object.assign(b.style, { position: '', top: '', left: '', right: '', overflow: '' }); scrollTo(0, lockY); lockY = null; }
  }
  function closeSheet() {
    sheet.classList.remove('open'); $('#scrim').classList.remove('show'); sheet.style.transform = '';
    lockScroll(false); sheetCtx = null;
  }
  function refreshSheet() {
    if (!sheetCtx) return;
    if (sheetCtx.kind === 'identity') idById(sheetCtx.id) ? showIdentity(sheetCtx.id) : closeSheet();
    if (sheetCtx.kind === 'account') accById(sheetCtx.id) ? showAccount(sheetCtx.id) : closeSheet();
  }
  (() => {
    let y0 = null, x0 = 0, dy = 0;
    sheet.addEventListener('touchstart', e => {
      const body = $('.sheet-body', sheet);
      if (innerWidth >= 700 || (body && body.scrollTop > 0 && !e.target.closest('.sheet-bar,.grabber'))) return;
      if (e.target.closest('input,textarea,.suggest,.ord-h')) return;
      y0 = e.touches[0].clientY; x0 = e.touches[0].clientX; dy = 0; sheet.classList.add('dragging');
    }, { passive: true });
    sheet.addEventListener('touchmove', e => {
      if (y0 === null) return;
      const raw = e.touches[0].clientY - y0;
      if (!dy && (raw < 0 || Math.abs(e.touches[0].clientX - x0) > Math.abs(raw))) { y0 = null; sheet.classList.remove('dragging'); return; }   // scrolling up: let the list scroll
      e.preventDefault();
      dy = Math.max(0, raw);
      if (!sheet._raf) sheet._raf = requestAnimationFrame(() => { sheet._raf = 0; if (y0 !== null) sheet.style.transform = `translateY(${dy}px)`; });
    }, { passive: false });
    $('#scrim').addEventListener('touchmove', e => e.preventDefault(), { passive: false });
    sheet.addEventListener('touchend', () => {
      if (y0 === null) return;
      sheet.classList.remove('dragging'); y0 = null; cancelAnimationFrame(sheet._raf); sheet._raf = 0;
      if (dy > 110) closeSheet(); else sheet.style.transform = '';
    });
  })();

  if (window.visualViewport) {
    const vv = visualViewport;
    const fit = () => {
      if (innerWidth >= 700) { sheet.style.bottom = ''; sheet.style.maxHeight = ''; return; }
      const kb = Math.max(0, innerHeight - vv.height - vv.offsetTop);
      sheet.style.bottom = kb > 80 ? kb + 'px' : '';
      sheet.style.maxHeight = kb > 80 ? (vv.height - 8) + 'px' : '';
    };
    vv.addEventListener('resize', fit); vv.addEventListener('scroll', fit);
  }
  document.addEventListener('focusin', e => { if (e.target.closest('.sheet') && /INPUT|TEXTAREA/.test(e.target.tagName)) setTimeout(() => e.target.scrollIntoView({ block: 'center', behavior: 'smooth' }), 300); });

  const bar = (left, title, right, rightAttr = '') => `<div class="sheet-bar"><button data-sheet-left>${left}</button><span class="t">${title}</span><button ${rightAttr}>${right}</button></div>`;
  const closeX = `<div class="sheet-bar float"><button class="x" data-close aria-label="关闭">${ICON.x}</button></div>`;

  function showIdentity(id) {
    const i = idById(id); if (!i) return;
    const accs = accountsOf(id), lg = i.type === 'login', binds = bindsOf(i), bound = lg ? [] : boundTo(id);
    // sites that sign in with a 微信 / QQ card bound to this number or address
    const direct = new Set(accs.map(a => a.id));
    const indirect = bound.map(b => [b, accountsOf(b.id).filter(a => !direct.has(a.id))]).filter(([, l]) => l.length);
    const idCell = (x, title) => `<button class="cell" data-identity="${x.id}">${idIcon(x)}<span class="cell-main"><span class="cell-title">${esc(title)}</span><span class="cell-sub">${esc(x.label ? lbl(x.label) + ' · ' + display(x) : display(x))}</span></span>${ICON.chev}</button>`;
    openSheet(`${closeX}
      <div class="sheet-body">
        <div class="cine idcine" style="--c:${ic(i)};--g:${skin(ic(i))}">
          <div class="id-aura"></div>
          ${walletCard(i, 'tabindex="-1" data-static')}
        </div>
        <div class="actions">
          <button class="action" data-copy-id="${i.id}">${ICON.copy}复制</button>
          <button class="action" data-edit-identity="${i.id}">${ICON.edit}编辑</button>
          <button class="action destructive" data-del-identity="${i.id}">${ICON.trash}删除</button>
        </div>
        ${i.notes ? `<div class="sec-title">备注</div><div class="notes">${esc(i.notes)}</div>` : ''}
        ${lg && binds.length ? `<div class="sec-title">${binds.length > 1 ? `绑定的 ${binds.length} 个手机号 / 邮箱` : '绑定'}</div><div class="group">${binds.map(v => idCell(v, `${typeName(v)} ${ttl(v)}`)).join('')}</div>` : ''}
        ${!lg ? `<div class="sec-title">绑定了这个号的${lgGroup()}</div><div class="group">${bound.map(b => idCell(b, `${LOGIN[provOf(b)].name} ${display(b)}`)).join('')}
          <button class="cell" data-new-bound="${i.id}"><span class="icon" style="background:rgba(127,127,127,.14);color:var(--tint)">${ICON.plus}</span><span class="cell-main"><span class="cell-title tint">添加绑定的 QQ / 微信 / Facebook / 支付宝</span><span class="cell-sub">自动绑定到这个${i.type === 'phone' ? '手机号' : '邮箱'}，不用再填一遍</span></span></button></div>` : ''}
        <div class="sec-title">${lg ? `用它登录的 ${accs.length} 个网站与 App` : `用它注册或绑定的 ${accs.length} 个网站与 App`}</div>
        <div class="cat-list" style="padding:0">${accs.map(a => reel(a)).join('')}
          <button class="reel" data-new="account" data-preset="${i.id}" style="color:var(--tint)"><span class="icon" style="background:rgba(255,255,255,.08);color:var(--tint)">${ICON.plus}</span><span class="reel-main"><span class="reel-title" style="font-weight:500">添加网站或 App</span></span></button>
        </div>
        ${indirect.map(([b, l]) => `<div class="sec-title">通过${esc(LOGIN[provOf(b)].short || LOGIN[provOf(b)].name)}登录 · ${l.length} 个（间接）</div><div class="cat-list indirect" style="padding:0">${l.map(a => reel(a)).join('')}</div>`).join('')}
      </div>`, { kind: 'identity', id });
  }

  function showAccount(id) {
    const a = accById(id); if (!a) return;
    const ids = a.identityIds.map(idById).filter(Boolean);
    const d = cleanDomain(a.domain);
    openSheet(`${closeX}
      <div class="sheet-body">
        <div class="cine">
          ${poster([a, a, a, a], 4, 'backdrop')}
          ${favIcon(a, 'lg')}
          <h2>${esc(a.name)}</h2>${a.handle ? `<p class="acc-handle">${esc(hd(a.handle))}</p>` : ''}
          <div class="caps"><span class="cap dim">${esc(a.category)}</span>${d ? `<a class="cap dim cap-link" href="https://${esc(d)}" target="_blank" rel="noopener" aria-label="打开网站 ${esc(d)}">${esc(d)}${ICON.open}</a>` : ''}</div>
        </div>
        <div class="actions">
          ${ids.length ? `<button class="action" data-copy-acc="${a.id}">${ICON.copy}复制账号</button>` : `<button class="action" disabled style="opacity:.4">${ICON.copy}复制账号<small class="action-sub">未关联身份</small></button>`}
          <button class="action" data-edit-account="${a.id}">${ICON.edit}编辑</button>
          <button class="action destructive" data-del-account="${a.id}">${ICON.trash}删除</button>
        </div>
        <div class="sec-title">怎么登录 / 用的身份</div>
        <div class="group">${ids.map(i => `<button class="cell" data-identity="${i.id}">${idIcon(i)}<span class="cell-main"><span class="cell-title">${esc(display(i))}</span>${i.label ? `<span class="cell-sub">${esc(lbl(i.label))}</span>` : ''}</span>${ICON.chev}</button>`).join('') || '<div class="cell" style="color:var(--secondary)">还没有选择身份，点编辑选一个</div>'}</div>
        ${a.notes ? `<div class="sec-title">备注</div><div class="notes">${esc(a.notes)}</div>` : ''}
        <p class="hint" style="margin-top:16px">添加于 ${new Date(a.createdAt || Date.now()).toLocaleDateString('zh-CN', { year: 'numeric', month: 'long', day: 'numeric' })}</p>
      </div>`, { kind: 'account', id });
  }

  // ---------- forms ----------
  function identityForm(existing, presetType, presetVia = '') {
    const startType = KINDS.includes(presetType) ? presetType : 'email';
    const i = existing || { type: startType, value: '', label: '', color: startType === 'login' ? LOGIN.wechat.color : COLORS[state.identities.length % COLORS.length], notes: '' };
    // 2.4: 微信 and QQ are the only login cards; an Apple ID is a flag on its email / phone
    let type = KINDS.includes(i.type) ? i.type : 'email', color = i.color, esim = i.esim === true, apple = i.apple === true, provider = LOGIN_PROVS.includes(provOf(i)) ? provOf(i) : 'wechat';
    // 2.5: several bindings (a phone and the QQ mailbox); from a phone's 「添加绑定的 QQ / 微信」 it starts bound to it
    let binds = existing ? bindsOf(i).map(v => v.id) : presetVia && idById(presetVia) ? [presetVia] : [], addNew = false;
    // a colour the user picked stays; otherwise a login card wears its provider's colour
    let touched = !!existing && !(i.type === 'login' && i.color === LOGIN[provider].color);
    // card background: bg = official id ('' none); pic = this device's own picture ('' none)
    let bg = existing?.bg || '', pic = existing ? picUrl(existing.pic) : '', picKeep = existing?.pic && !pic ? existing.pic : '';
    // 2.8 运营商: '' = 自动 (from the number), one of CARRIERS, or the user's own text ('*' while 自定义 is picked)
    const car0 = typeof i.carrier === 'string' ? i.carrier.trim() : '';
    let carPick = !car0 ? '' : CARRIERS.includes(car0) ? car0 : '*', carCustom = carPick === '*' ? car0 : '';
    const carHtml = (val = i.value) => { const auto = carrier(val) || '未识别';
      return [['', `自动`, auto], ...CARRIERS.map(c => [c, c, '']), ['*', '自定义', '其他运营商或虚拟运营商']].map(([v, t, sub]) =>
        `<button class="check-cell ${carPick === v ? 'on' : ''}" data-car="${v}"><i style="background:var(--tertiary)"></i><span class="cell-main"><span class="cell-title">${esc(t)}</span>${sub ? `<span class="cell-sub">${esc(sub)}</span>` : ''}</span>${ICON.tick}</button>`).join(''); };
    const PH = { email: ['地址', 'name@example.com', 'email'], phone: ['号码', '+86 138 0000 0000', 'tel'] };
    const ph = () => type === 'login' ? [LOGIN[provider].field, LOGIN[provider].ph, 'text'] : PH[type];
    const palette = () => { const p = type === 'login' ? [LOGIN.wechat.color, LOGIN.qq.color, LOGIN.facebook.color, LOGIN.alipay.color, ...COLORS] : [...COLORS]; if (!p.includes(color)) p.unshift(color); return p; };
    const colorsHtml = () => palette().map(c => `<button class="color ${c === color ? 'active' : ''}" style="--c:${c};--g:${skin(c)}" data-c="${c}" aria-label="${SKINS[c] ? SKINS[c][0] : c}"><span>${SKINS[c] ? SKINS[c][0] : ''}</span></button>`).join('');
    const bgsHtml = () => `<button class="bgpick ${!bg && !pic && !picKeep ? 'active' : ''}" data-bg=""><span>无</span></button>` +
      (picKeep ? `<button class="bgpick active" data-bg="pic"><span>其他设备上的图片</span></button>` : '') +
      BGS.map(b => `<button class="bgpick ${!pic && bg === b.id ? 'active' : ''}" data-bg="${b.id}" style="background-image:url('${b.src}')" aria-label="${esc(b.name)}"></button>`).join('') +
      (pic ? `<button class="bgpick active" data-bg="pic" style="background-image:url('${pic}')" aria-label="我的图片"></button>` : '') +
      `<label class="bgpick add" aria-label="从相册选择">${ICON.plus}<span>${pic ? '换一张' : '自己的图片'}</span><input type="file" accept="image/*" id="fBgFile" hidden></label>`;
    const viaHtml = () => { const opts = state.identities.filter(x => (x.type === 'email' || x.type === 'phone') && x.id !== existing?.id);
      return `<button class="check-cell ${binds.length || addNew ? '' : 'on'}" data-via=""><i style="background:var(--tertiary)"></i><span class="cell-main"><span class="cell-title">不绑定</span></span>${ICON.tick}</button>` +
        opts.map(x => `<button class="check-cell ${binds.includes(x.id) ? 'on' : ''}" data-via="${x.id}" style="--c:${ic(x)}"><i></i><span class="cell-main"><span class="cell-title">${esc(ttl(x))}${appleTag(x)}</span><span class="cell-sub">${esc(typeName(x))}${x.label ? ' · ' + esc(display(x)) : ''}</span></span>${ICON.tick}</button>`).join('') +
        `<button class="check-cell ${addNew ? 'on' : ''}" data-via="+"><i style="background:var(--tint)"></i><span class="cell-main"><span class="cell-title">新的手机号或邮箱</span><span class="cell-sub">上面没有时再填</span></span>${ICON.tick}</button>`; };
    const [l0, p0, m0] = ph();
    openSheet(`${bar('取消', existing ? '编辑' : '新身份', existing ? '保存' : '添加', 'id="saveIdentity"')}
      <div class="sheet-body form">
        <div class="preview" id="preview"></div>
        <div class="seg-inline three" id="typeSeg" style="--k:${KINDS.indexOf(type)}"><span class="thumb"></span><button data-v="email">邮箱</button><button data-v="phone">手机号</button><button data-v="login">社交账号</button></div>
        <div id="provBox" ${type === 'login' ? '' : 'hidden'}><div class="prov-pills" id="provPills"><button data-p="wechat" class="${provider === 'wechat' ? 'on' : ''}">${ICON.wechat}微信</button><button data-p="qq" class="${provider === 'qq' ? 'on' : ''}">${ICON.qq}QQ</button><button data-p="facebook" class="${provider === 'facebook' ? 'on' : ''}">${ICON.facebook}Facebook</button><button data-p="alipay" class="${provider === 'alipay' ? 'on' : ''}">${ICON.alipay}支付宝</button></div></div>
        <div class="group" style="margin-top:16px">
          <div class="field" id="valueField"><label id="valueLabel">${l0}</label><input id="fValue" value="${esc(i.value)}" inputmode="${m0}" autocapitalize="off" autocorrect="off" spellcheck="false" placeholder="${p0}"></div>
          <div class="field"><label>标签</label><input id="fLabel" value="${esc(i.label)}" placeholder="主力、小号、工作…"></div>
        </div>
        <div id="appleBox" ${type === 'login' ? 'hidden' : ''}>
          <div class="group" style="margin-top:16px"><label class="field switch-row"><span>${ICON.apple}也是 Apple ID</span><input type="checkbox" class="switch" id="fApple" ${apple ? 'checked' : ''}></label></div>
          <p class="hint">Apple ID 就是某个邮箱或手机号，打开这个开关就行，不用单独建卡。</p>
        </div>
        <div id="esimBox" ${type === 'phone' ? '' : 'hidden'}>
          <div class="group" style="margin-top:16px"><label class="field switch-row"><span>eSIM</span><input type="checkbox" class="switch" id="fEsim" ${esim ? 'checked' : ''}></label></div>
          <p class="hint">eSIM 没有实体卡，换手机时记得转移。</p>
          <div class="sec-title">运营商</div>
          <div class="group" id="carPicks">${carHtml()}</div>
          <div class="group" id="carCustomBox" style="margin-top:8px" ${carPick === '*' ? '' : 'hidden'}><div class="field"><label>运营商</label><input id="fCarrier" value="${esc(carCustom)}" placeholder="例如 Google Fi、小米移动" autocorrect="off" spellcheck="false"></div></div>
          <p class="hint">携号转网后号段看不出运营商，在这里改成实际的就行。</p>
        </div>
        <div id="viaBox" ${type === 'login' ? '' : 'hidden'}>
          <div class="sec-title">绑定的手机号/邮箱（可多选）</div>
          <div class="group" id="viaPicks">${viaHtml()}</div>
          <div class="group" id="viaNewBox" style="margin-top:8px" ${addNew ? '' : 'hidden'}><div class="field"><label>号码</label><input id="fViaNew" placeholder="手机号或邮箱" autocapitalize="off" autocorrect="off" spellcheck="false"></div></div>
          <p class="hint">从已有的卡里选，不用再填一遍。QQ 同时绑了手机号和 QQ 邮箱，就两个都选上。</p>
        </div>
        <div class="sec-title">卡面</div>
        <div class="group"><div class="colors" id="colors">${colorsHtml()}</div></div>
        <div class="sec-title">卡片背景</div>
        <div class="group"><div class="bgpicks" id="bgPicks">${bgsHtml()}</div></div>
        <p class="hint">${BGS.length ? '官方背景会跟着同步；' : ''}自己选的图片只保存在这个浏览器里，网页版不同步图片。</p>
        <div class="sec-title">备注</div>
        <div class="group"><div class="field stack"><textarea id="fNotes" placeholder="运营商、是否实名、找回方式">${esc(i.notes || '')}</textarea></div></div>
        <p class="hint">不要在这里填写密码。</p>
      </div>`, { kind: 'form' });
    setTimeout(() => {
      const carVal = () => carPick === '*' ? ($('#fCarrier')?.value || '').trim() : carPick;
      const preview = () => {
        const tmp = { _bg: pic || officialBg(bg), id: existing?.id || '_new', type, value: $('#fValue').value.trim() || ph()[1].split(' 或')[0], label: $('#fLabel').value.trim(), color, notes: $('#fNotes').value.trim(), ...(type === 'phone' && esim ? { esim: true } : {}), ...(type === 'phone' && carVal() ? { carrier: carVal() } : {}), ...(type !== 'login' && apple ? { apple: true } : {}), ...(type === 'login' ? setBinds({ id: existing?.id || '_new', provider }, binds) : {}) };
        const html = walletCard(tmp, 'tabindex="-1" data-static data-reveal');
        const box = $('#preview'); box.innerHTML = html; fixStack(box);
      };
      const wireColors = () => $$('#colors .color').forEach(b => b.onclick = () => { color = b.dataset.c; touched = true; $$('#colors .color').forEach(x => x.classList.toggle('active', x === b)); preview(); });
      const repaint = () => {
        $('#typeSeg').style.setProperty('--k', KINDS.indexOf(type));
        $('#esimBox').hidden = type !== 'phone'; $('#appleBox').hidden = type === 'login'; $('#provBox').hidden = $('#viaBox').hidden = type !== 'login';
        $$('#provPills button').forEach(b => b.classList.toggle('on', b.dataset.p === provider));
        if (!touched) color = type === 'login' ? LOGIN[provider].color : (existing && existing.type !== 'login' ? existing.color : COLORS[state.identities.length % COLORS.length]);
        $('#colors').innerHTML = colorsHtml(); wireColors();
        const [lb, p, m] = ph(); $('#valueLabel').textContent = lb; const f = $('#fValue'); f.placeholder = p; f.inputMode = m;
        preview();
      };
      preview(); wireColors();
      const wireBgs = () => {
        $$('#bgPicks [data-bg]').forEach(b => b.onclick = () => { const v = b.dataset.bg; if (v !== 'pic') { bg = v; pic = ''; picKeep = ''; } $('#bgPicks').innerHTML = bgsHtml(); wireBgs(); preview(); });
        $('#fBgFile').onchange = async e => {
          const f = e.target.files?.[0]; if (!f) return;
          try { pic = await makeBg(f); bg = ''; picKeep = ''; } catch { toast('这张图片打不开'); return; }
          $('#bgPicks').innerHTML = bgsHtml(); wireBgs(); preview();
        };
      };
      wireBgs();
      ['#fValue', '#fLabel', '#fNotes', '#fCarrier'].forEach(s => $(s).addEventListener('input', preview));
      const wireCar = () => { $('#carPicks').innerHTML = carHtml($('#fValue').value.trim()); };
      $('#fValue').addEventListener('input', () => { if (type === 'phone' && !carPick) wireCar(); });
      $('#carPicks').onclick = e => {
        const b = e.target.closest('[data-car]'); if (!b) return;
        carPick = b.dataset.car; wireCar(); $('#carCustomBox').hidden = carPick !== '*';
        if (carPick === '*') $('#fCarrier').focus();
        preview();
      };
      $$('#typeSeg button').forEach(b => b.onclick = () => { type = b.dataset.v; repaint(); });
      $$('#provPills button').forEach(b => b.onclick = () => { provider = b.dataset.p; repaint(); });
      $('#viaPicks').onclick = e => {
        const b = e.target.closest('[data-via]'); if (!b) return; const v = b.dataset.via;
        if (!v) { binds = []; addNew = false; } else if (v === '+') addNew = !addNew; else binds = binds.includes(v) ? binds.filter(x => x !== v) : [...binds, v];
        $('#viaPicks').innerHTML = viaHtml(); $('#viaNewBox').hidden = !addNew; if (addNew && v === '+') $('#fViaNew').focus(); preview();
      };
      $('#fEsim').onchange = e => { esim = e.target.checked; preview(); };
      $('#fApple').onchange = e => { apple = e.target.checked; preview(); };
      $('#saveIdentity').onclick = async () => {
        const value = $('#fValue').value.trim();
        const err = idValueError(type === 'login' ? provider : type, value);
        if (err) {
          const f = $('#valueField'); f.classList.remove('invalid'); void f.offsetWidth; f.classList.add('invalid'); $('#fValue').focus();
          toast(err); return;
        }
        // never two cards for one email / number: open the one that's already there
        const key = idKey(type === 'login' ? { type, provider, value } : { type, value });
        const dup = key && state.identities.find(x => x.id !== existing?.id && idKey(x) === key);
        if (dup) { if (existing) { toast('这个身份已经有了'); return; } setKind(dup.type, dup.id); render(); showIdentity(dup.id); toast('已经有这个身份了，直接打开它'); return; }
        const bind = binds.filter(idById);
        if (type === 'login' && addNew) {
          const nv = $('#fViaNew').value.trim();
          if (nv) {
            const t = nv.includes('@') ? 'email' : 'phone', e2 = idValueError(t, nv);
            if (e2) { toast(e2); $('#fViaNew').focus(); return; }
            const n = ensureIdentity({ type: t, value: nv }).id; if (!bind.includes(n)) bind.push(n);
          }
        }
        // a QQ / Facebook whose value is an email (or phone) you already have is bound to it too, without typing it twice
        if (type === 'login') for (const m of autoBinds(provider, value)) if (!bind.includes(m)) bind.push(m);
        const data = { type, value, label: $('#fLabel').value.trim(), color, notes: $('#fNotes').value.trim() };
        if (type === 'phone' && esim) data.esim = true;
        if (type === 'phone' && carVal()) data.carrier = carVal();
        if (type !== 'login' && apple) data.apple = true;
        if (type === 'login') data.provider = provider;
        if (bg && !pic) data.bg = bg;
        // the own picture: stored here by content id; a card whose picture lives on another device keeps its id
        let picOk = true;
        if (pic) { try { data.pic = await picId(pic); if (!picUrl(data.pic)) localStorage.setItem(PIC_KEY(data.pic), pic); } catch { picOk = false; delete data.pic; } }
        else if (picKeep) data.pic = picKeep;
        let id;
        if (existing) {
          Object.assign(existing, data);
          if (!data.esim) delete existing.esim; if (!data.carrier) delete existing.carrier; if (!data.apple) delete existing.apple; if (!data.provider) delete existing.provider;
          // a picture of this device's own replaces the official one here; the synced id goes so other devices show the colour
          if (!data.bg) delete existing.bg; if (!data.pic) delete existing.pic;
          if (type === 'login') setBinds(existing, bind);
          delete existing.demo;   // edited by the user: a sample card becomes theirs
          id = existing.id;
        } else { id = uid(); state.identities.push(type === 'login' ? setBinds({ id, ...data }, bind) : { id, ...data }); }
        setKind(type, id); save(); render(); showIdentity(id); toast(!picOk ? '图片太大，存不下，换一张小一点的' : existing ? '已保存' : '已添加');
      };
      if (!existing) $('#fValue').focus();
    }, 0);
  }

  // ---------- custom icons ----------
  // any image → center-cropped 128×128 data: URL; PNG, or JPEG when the PNG is over ~24 KB
  async function makeIcon(blob) {
    let img;
    try { img = await createImageBitmap(blob); }
    catch { img = await new Promise((ok, no) => { const u = URL.createObjectURL(blob), im = new Image(); im.onload = () => { URL.revokeObjectURL(u); ok(im); }; im.onerror = () => { URL.revokeObjectURL(u); no(); }; im.src = u; }); }
    const w = img.width, h = img.height, side = Math.min(w, h); if (!side) throw 0;
    const c = document.createElement('canvas'); c.width = c.height = 128;
    const g = c.getContext('2d'); g.imageSmoothingQuality = 'high';
    g.drawImage(img, (w - side) / 2, (h - side) / 2, side, side, 0, 0, 128, 128);
    img.close?.();
    const png = c.toDataURL('image/png');
    if ((png.length - 22) * 3 / 4 <= 24 * 1024) return png;
    const j = document.createElement('canvas'); j.width = j.height = 128;
    const jg = j.getContext('2d'); jg.fillStyle = '#fff'; jg.fillRect(0, 0, 128, 128); jg.drawImage(c, 0, 0);   // JPEG has no transparency
    return j.toDataURL('image/jpeg', 0.85);
  }
  // App Store search (iTunes Search API: free, no key, CORS *)
  const storeName = t => {
    t = (t || '').trim();
    // "Name - slogan" first; else the first bare dash that isn't inside a word like "Wi-Fi"
    let k = t.search(/\s[-–—]\s/);
    if (k < 0) for (let n = 0; n < t.length; n++) {
      if (!'-–—'.includes(t[n])) continue;
      if (t[n] === '-' && /[A-Za-z0-9]/.test(t[n - 1] || '') && /[A-Za-z0-9]/.test(t[n + 1] || '')) continue;
      k = n; break;
    }
    const head = k > 0 ? t.slice(0, k).trim() : '';
    return head.length >= 2 ? head : t;
  };
  const GENRE = { 'Social Networking': '社交', 'Shopping': '购物', 'Finance': '支付金融', 'Developer Tools': '开发', 'Games': '游戏', 'Entertainment': '娱乐', 'Music': '娱乐', 'Video': '娱乐', 'Photo & Video': '娱乐', 'Travel': '出行', 'Navigation': '出行', 'Lifestyle': '生活', 'Food & Drink': '生活',
    '社交': '社交', '社交网络': '社交', '购物': '购物', '财务': '支付金融', '财经': '支付金融', '开发工具': '开发', '游戏': '游戏', '娱乐': '娱乐', '音乐': '娱乐', '摄影与录像': '娱乐', '旅游': '出行', '旅行': '出行', '导航': '出行', '生活': '生活', '美食佳饮': '生活' };
  // 生活 (Lifestyle, Food & Drink) is a catch-all genre: only when nothing more specific fits
  const storeCat = r => { const hits = [r.primaryGenreName, ...(r.genres || [])].map(g => GENRE[g]).filter(Boolean); return hits.find(c => c !== '生活') || hits[0] || '工具'; };
  const storeArt = r => r.artworkUrl512 || (r.artworkUrl100 || '').replace(/100x100/, '256x256');
  // 2.5: adult apps never show up in search. An 18+ rating, a frequent / intense (or graphic) sexual-content
  // or nudity advisory, or an adult word in the name or genre. Mild advisories (common on social apps and
  // games) are fine. Mirrors Model.kt / AppStore.swift.
  const ADULT_WORDS = /\b(sex|sexy|porn|porno|nsfw|hentai|adult|xxx|nude|nudes|onlyfans|camgirl|hookup)\b|18\s*\+|18禁|性爱|色情|约炮|裸聊|福利姬|情色|黄片|一夜情|成年人|av女优|成人(?!教育|高考|自考|学历|英语|本科|大学|学习)/i;
  function isAdultApp(r) {
    if ([r.contentAdvisoryRating, r.trackContentRating].some(x => String(x || '').trim().startsWith('18'))) return true;
    if ((r.advisories || []).some(a => /sexual|nudity|性内容|性相关|裸露|色情/i.test(a) && /\b(frequent|intense|graphic)\b|频繁|强烈|极端|大量/i.test(a))) return true;
    return [r.trackName, r.primaryGenreName, ...(r.genres || [])].some(x => ADULT_WORDS.test(String(x || '')));
  }
  async function storeSearch(q) {
    const r = await fetch(`https://itunes.apple.com/search?term=${encodeURIComponent(q)}&country=cn&entity=software&limit=10&explicit=No`);
    if (!r.ok) throw 0;
    return ((await r.json()).results || []).filter(x => x.trackName && (x.artworkUrl100 || x.artworkUrl512) && !isAdultApp(x));
  }
  // no online domain lookup: the app stays offline apart from the App Store search
  async function siteLookup() { return []; }
  async function storeIcon(url) {
    if (!/^https:\/\/[a-z0-9.-]+\.mzstatic\.com\//.test(url)) throw 0;
    const r = await fetch(url, { mode: 'cors' }); if (!r.ok) throw 0;
    return makeIcon(await r.blob());
  }

  // 怎么登录 / 用哪个身份: every email, phone, 微信 and QQ in one list (Apple IDs badged), and 新建 only when none fits
  const pickRank = i => i.type === 'email' ? 0 : i.type === 'phone' ? 1 : provOf(i) === 'alipay' ? 5 : provOf(i) === 'facebook' ? 4 : provOf(i) === 'qq' ? 3 : 2;
  function idPicksHtml(sel) {
    // 2.5: a 微信 / QQ sits right under the (first) phone or email it is bound to: "QQ •••45 · 绑定 尾号 7553"
    const cell = i => { const lg = i.type === 'login', bt = lg ? bindTag(i) : '';
      return `<button class="check-cell ${sel.has(i.id) ? 'on' : ''}${lg && bt ? ' nested' : ''}" data-id="${i.id}" style="--c:${ic(i)}">${lg ? `<span class="lg-glyph lg-${provOf(i)}" style="--g:${skin(ic(i))}">${idGlyph(i)}</span>` : '<i></i>'}<span class="cell-main"><span class="cell-title">${esc(lg ? `${LOGIN[provOf(i)].name} ${display(i)}${bt ? ' · 绑定 ' + bt : ''}` : ttl(i))}${appleTag(i)}</span>${lg ? (i.label ? `<span class="cell-sub">${esc(lbl(i.label))}</span>` : '') : i.label ? `<span class="cell-sub">${esc(display(i))}</span>` : ''}</span>${ICON.tick}</button>`; };
    const sorted = state.identities.map((i, k) => [i, k]).filter(([i]) => KINDS.includes(i.type)).sort((x, y) => pickRank(x[0]) - pickRank(y[0]) || x[1] - y[1]).map(x => x[0]);
    const under = new Map(), loose = [];
    for (const i of sorted.filter(x => x.type === 'login')) { const b = viaOf(i); if (b) { if (!under.has(b.id)) under.set(b.id, []); under.get(b.id).push(i); } else loose.push(i); }
    const list = sorted.filter(i => i.type !== 'login').flatMap(i => [i, ...(under.get(i.id) || [])]).concat(loose);
    return `<div class="sec-title">怎么登录 / 用哪个身份</div><div class="group id-picks" id="idPicks">${list.map(cell).join('')}
        <button class="check-cell" id="newIdBtn"><i style="background:var(--tint)"></i><span class="cell-main"><span class="cell-title" style="color:var(--tint)">新建身份</span><span class="cell-sub">${list.length ? '上面都不是，再新建一个邮箱、手机号、微信、QQ、Facebook 或支付宝' : '先建一个邮箱、手机号、微信、QQ、Facebook 或支付宝'}</span></span></button></div>
      <div id="newIdBox" hidden>
        <div class="prov-pills" id="nType"><button data-v="email">${ICON.email}邮箱</button><button data-v="phone">${ICON.phone}手机号</button><button data-v="wechat">${ICON.wechat}微信</button><button data-v="qq">${ICON.qq}QQ</button><button data-v="facebook">${ICON.facebook}Facebook</button><button data-v="alipay">${ICON.alipay}支付宝</button></div>
        <div class="group" style="margin-top:10px"><div class="field"><input id="nValue" autocapitalize="off" autocorrect="off" spellcheck="false"></div></div>
        <div id="nViaBox" hidden><div class="sec-title">绑定的手机号/邮箱（从已有的里选）</div><div class="group" id="nVia"></div></div>
        <button class="btn-filled" id="nMake" style="width:100%;margin-top:12px">添加并选上</button>
      </div>`;
  }
  function wirePicks(sel) {
    $$('#idPicks .check-cell[data-id]').forEach(b => b.onclick = () => { const id = b.dataset.id; sel.has(id) ? sel.delete(id) : sel.add(id); b.classList.toggle('on'); });
    const btn = $('#newIdBtn'); if (!btn) return;
    let nt = 'email', nvia = '';
    const PHN = { email: ['name@example.com', 'email'], phone: ['+86 138 0000 0000', 'tel'], wechat: ['微信号（wxid 或自定义）', 'text'], qq: ['QQ 号或 QQ 邮箱', 'text'], facebook: ['Facebook 用户名、ID、邮箱或手机号', 'text'], alipay: ['支付宝绑定的手机号或邮箱', 'text'] };
    const paint = () => {
      $$('#nType button').forEach(b => b.classList.toggle('on', b.dataset.v === nt));
      const f = $('#nValue'); f.placeholder = PHN[nt][0]; f.inputMode = PHN[nt][1];
      const lg = LOGIN_PROVS.includes(nt); $('#nViaBox').hidden = !lg;
      if (!lg) return;
      const opts = state.identities.filter(x => x.type === 'email' || x.type === 'phone');
      $('#nVia').innerHTML = `<button class="check-cell ${nvia ? '' : 'on'}" data-v=""><i style="background:var(--tertiary)"></i><span class="cell-main"><span class="cell-title">不绑定</span></span>${ICON.tick}</button>` +
        opts.map(x => `<button class="check-cell ${nvia === x.id ? 'on' : ''}" data-v="${x.id}" style="--c:${ic(x)}"><i></i><span class="cell-main"><span class="cell-title">${esc(ttl(x))}${appleTag(x)}</span><span class="cell-sub">${esc(typeName(x))}${x.label ? ' · ' + esc(display(x)) : ''}</span></span>${ICON.tick}</button>`).join('');
      $$('#nVia .check-cell').forEach(b => b.onclick = () => { nvia = b.dataset.v; $$('#nVia .check-cell').forEach(x => x.classList.toggle('on', x === b)); });
    };
    btn.onclick = () => { const box = $('#newIdBox'); box.hidden = !box.hidden; if (!box.hidden) { paint(); $('#nValue').focus(); } };
    $$('#nType button').forEach(b => b.onclick = () => { nt = b.dataset.v; paint(); });
    $('#nMake').onclick = () => {
      const value = $('#nValue').value.trim(), err = idValueError(nt, value);
      if (err) { toast(err); $('#nValue').focus(); return; }
      const t = nt === 'email' || nt === 'phone' ? { type: nt, value } : { type: 'login', provider: nt, value };
      const k = idKey(t), had = k && state.identities.find(x => idKey(x) === k);
      const made = had || ensureIdentity(t);
      if (!had && t.type === 'login') {
        const v = nvia ? [nvia] : [];
        for (const m of autoBinds(nt, value)) if (!v.includes(m)) v.push(m);
        setBinds(made, v);
      }
      sel.add(made.id);
      if (!had) { save(); render(); }
      toast(had ? '已经有这个身份，已直接选上' : '已添加并选上');
      $('#idPicksWrap').innerHTML = idPicksHtml(sel); wirePicks(sel);
    };
  }

  // draft: what the form held before 编辑分类… (it comes back exactly as it was, its category following a rename)
  function accountForm(existing, presetId, presetName = '', draft = null) {
    const a = draft || existing || { name: presetName, domain: '', category: '其他', identityIds: presetId ? [presetId] : [], notes: '' };
    const sel = new Set(a.identityIds);
    let cat = draft ? catFollow(a.category) : a.category, icon = customIcon(a) || '', iconSeq = 0;
    const catOpts = () => { const l = catList(); return l.includes(cat) ? l : [...l.slice(0, -1), cat, OTHER]; };
    openSheet(`${bar('取消', existing ? '编辑' : '新网站或 App', existing ? '保存' : '添加', 'id="saveAccount"')}
      <div class="sheet-body form">
        <div class="form-hero" id="aHero"></div>
        <input type="file" id="iconFile" accept="image/*" hidden>
        ${existing ? `<div class="icon-search" id="iconSearch" hidden>
          <div class="sec-title">从 App Store 搜索图标</div>
          <div class="group"><div class="field"><input id="isQ" placeholder="App 名称" autocomplete="off" enterkeyhint="search"><button class="is-cancel" id="isCancel">取消</button></div>
          <div class="is-list" id="isList"></div></div>
        </div>` : ''}
        <div class="group">
          <div class="field" id="nameField"><label>名称</label><input id="aName" value="${esc(a.name)}" placeholder="GitHub、淘宝、微信…" autocomplete="off"></div>
          <div class="suggest" id="suggest"></div>
          <div class="field"><label>账号名</label><input id="aHandle" value="${esc(a.handle || '')}" autocapitalize="off" autocorrect="off" spellcheck="false" placeholder="选填，用户名、昵称或 UID"></div>
          <div class="field"><label>网址</label><input id="aDomain" value="${esc(a.domain)}" inputmode="url" autocapitalize="off" autocorrect="off" spellcheck="false" placeholder="选填，用来显示图标；不知道可以不填"></div>
          <div class="suggest" id="webSuggest"></div>
        </div>
        <p class="hint dup" id="dupHint" hidden></p>
        <div id="idPicksWrap">${idPicksHtml(sel)}</div>
        <p class="hint">可以多选：比如用邮箱注册、再绑了手机号，或者用微信、QQ 登录。是 Apple ID 的邮箱会带 Apple 标记。</p>
        <div class="sec-title">分类</div>
        <div class="group"><div class="cats" id="catPicks">${catOpts().map(c => `<button class="${c === cat ? 'active' : ''}" data-c="${esc(c)}">${esc(c)}</button>`).join('')}<button class="cat-edit" id="catEdit">编辑分类…</button></div></div>
        <div class="sec-title">备注</div>
        <div class="group"><div class="field stack"><textarea id="aNotes" placeholder="是否开了两步验证、用户名、会员到期日">${esc(a.notes || '')}</textarea></div></div>
        <p class="hint">不要在这里填写密码。</p>
      </div>`, { kind: 'form' });
    setTimeout(() => {
      const setCat = c => { cat = c; $$('#catPicks button').forEach(x => x.classList.toggle('active', x.dataset.c === c)); };
      $$('#catPicks button[data-c]').forEach(b => b.onclick = () => setCat(b.dataset.c));
      // 编辑分类…: the manager opens in this sheet, and its 完成 brings the form back as it was
      $('#catEdit').onclick = () => {
        const d = { ...(existing || {}), name: $('#aName').value, handle: $('#aHandle').value, domain: $('#aDomain').value, category: cat, identityIds: [...sel], notes: $('#aNotes').value };
        if (icon) d.icon = icon; else delete d.icon;
        catSheet(() => accountForm(existing && accById(existing.id) ? accById(existing.id) : null, presetId, presetName, d));
      };
      wirePicks(sel);
      const hero = () => {
        const name = $('#aName').value.trim(), dom = cleanDomain($('#aDomain').value);
        const key = name + '|' + dom + '|' + icon.length + icon.slice(-24); const h = $('#aHero'); if (h.dataset.k === key) return; h.dataset.k = key;
        const fake = { name: name || '?', domain: dom, icon };
        h.style.setProperty('--pc', name || icon ? brand(fake) : 'transparent');
        h.innerHTML = `<button class="hero-icon" id="heroIcon" aria-label="更换图标">${name || icon ? favIcon(fake, 'lg') : `<span class="icon lg" style="background:rgba(255,255,255,.08);color:var(--tertiary)">${ICON.plus}</span>`}<i class="hero-edit">${ICON.edit}</i></button><b>${esc(name || '新网站或 App')}</b>
          <div class="icon-menu" id="iconMenu">${existing ? `<button data-im="store"><span>从 App Store 搜索</span>${ICON.apple}</button>` : ''}<button data-im="pick"><span>从相册选择</span><svg viewBox="0 0 24 24"><rect x="3" y="4.5" width="18" height="15" rx="2.5"/><circle cx="9" cy="10" r="1.8"/><path d="m4 17.5 5-4.5 4 3.5 3-2.5 4 3.5"/></svg></button>${icon ? `<button data-im="reset"><span>使用默认图标</span><svg viewBox="0 0 24 24"><path d="M4 12a8 8 0 1 0 2.4-5.7M4 4v4.5h4.5"/></svg></button>` : ''}</div>`;
        $('#heroIcon').onclick = e => { e.stopPropagation(); $('#iconMenu').classList.toggle('open'); };
        $$('#iconMenu button').forEach(b => b.onclick = e => {
          e.stopPropagation(); $('#iconMenu').classList.remove('open');
          if (b.dataset.im === 'pick') $('#iconFile').click(); else if (b.dataset.im === 'store') openIconSearch(); else setIcon('');
        });
        const dup = name && state.accounts.find(x => x !== existing && x.name.toLowerCase() === name.toLowerCase());
        const dh = $('#dupHint');
        if (dup) { dh.hidden = false; dh.innerHTML = `已经记录过 ${esc(dup.name)}${dup.handle ? `（${esc(dup.handle)}）` : ''}。是另一个账号的话，填个账号名区分。`; } else dh.hidden = true;
      };
      const setIcon = v => { iconSeq++; iconBusy = false; icon = v || ''; hero(); };
      // 更换图标 › 从 App Store 搜索 (edit form only): search by name, tap a result to use its artwork as the icon
      let isRes = [], isSeq = 0, isT, iconBusy = false;
      const isClose = () => { clearTimeout(isT); isSeq++; const b = $('#iconSearch'); if (b) b.hidden = true; };
      const isDraw = (msg) => {
        const l = $('#isList'); if (!l) return;
        l.innerHTML = msg ? `<p class="is-msg">${esc(msg)}</p>` : isRes.map((r, i) => { const host = cleanDomain(r.sellerUrl || ''), sub = host || storeCat(r);
          return `<button data-is="${i}"><span class="icon fav full"><img alt="" loading="lazy" decoding="async" width="64" height="64" src="${esc(r.artworkUrl100 || storeArt(r))}"></span><span class="is-t"><b>${esc(storeName(r.trackName))}</b>${sub ? `<small>${esc(sub)}</small>` : ''}</span></button>`; }).join('');
        $$('#isList button[data-is]').forEach(b => b.onclick = () => { pickStoreIcon(isRes[b.dataset.is]); isClose(); });
      };
      const isSearch = (now = false) => {
        clearTimeout(isT); const q = $('#isQ').value.trim(), seq = ++isSeq;
        if (!q) { isRes = []; return isDraw('输入 App 名称搜索'); }
        isT = setTimeout(() => {
          isDraw('正在搜索…');
          storeSearch(q).then(res => { if (seq !== isSeq) return; isRes = res; isDraw(res.length ? '' : '没有找到'); })
            .catch(() => { if (seq === isSeq) { isRes = []; isDraw('网络不可用'); } });
        }, now ? 0 : 350);
      };
      const openIconSearch = () => {
        const b = $('#iconSearch'); if (!b) return;
        b.hidden = false; $('#isQ').value = $('#aName').value.trim(); isSearch(true);
        b.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
        if (matchMedia('(hover:hover)').matches) $('#isQ').focus({ preventScroll: true });
      };
      const pickStoreIcon = r => {
        const seq = ++iconSeq, prev = icon; iconBusy = true;
        // show the small artwork right away, then swap in the downscaled copy that gets saved (same as adding)
        $('#aHero').dataset.k = '';
        const h = $('#heroIcon .icon'); if (h) h.outerHTML = `<span class="icon fav full lg"><img alt="" width="64" height="64" src="${esc(r.artworkUrl100 || storeArt(r))}"></span>`;
        storeIcon(storeArt(r)).catch(() => storeIcon(r.artworkUrl100)).then(v => { if (seq === iconSeq) setIcon(v); })
          .catch(() => { if (seq === iconSeq) { setIcon(prev); toast(navigator.onLine === false ? '网络不可用' : '图标下载失败，换一个试试'); } });
      };
      if ($('#iconSearch')) {
        $('#isQ').addEventListener('input', () => isSearch());
        $('#isQ').addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); isSearch(true); } });
        $('#isCancel').onclick = isClose;
      }
      document.addEventListener('click', function off(e) { const m = $('#iconMenu'); if (!m) return document.removeEventListener('click', off, true); if (!e.target.closest('#iconMenu,#heroIcon')) m.classList.remove('open'); }, true);
      $('#iconFile').onchange = async e => {
        const f = e.target.files[0]; e.target.value = ''; if (!f) return;
        const seq = ++iconSeq;
        try { const v = await makeIcon(f); if (seq === iconSeq) setIcon(v); } catch { toast('这张图片读不了，换一张试试'); }
      };
      hero();
      const applyPreset = p => { $('#aName').value = p[0]; $('#aDomain').value = p[1]; setCat(catOr(p[2])); store = []; storeQ = ''; $('#suggest').innerHTML = ''; $('#webSuggest').innerHTML = ''; setIcon(p[4] || ''); };
      const applyStore = r => {
        $('#aName').value = storeName(r.trackName);
        const host = cleanDomain(r.sellerUrl || ''); if (host) $('#aDomain').value = host;
        setCat(catOr(storeCat(r))); store = []; storeQ = ''; $('#suggest').innerHTML = '';
        const seq = ++iconSeq; iconBusy = true;
        // show the small artwork right away, then swap in the downscaled copy that gets saved
        icon = ''; hero();
        const h = $('#heroIcon .icon'); if (h) h.outerHTML = `<span class="icon fav full lg"><img alt="" width="64" height="64" src="${esc(r.artworkUrl100 || storeArt(r))}"></span>`;
        storeIcon(storeArt(r)).catch(() => storeIcon(r.artworkUrl100)).then(v => { if (seq === iconSeq) setIcon(v); }).catch(() => { if (seq === iconSeq) { iconBusy = false; $('#aHero').dataset.k = ''; hero(); } });
      };
      let store = [], storeQ = '', storeSeq = 0, storeT;
      let web = [], webQ = '', webSeq = 0, webT;   // official sites found online for a name we don't know
      const webDraw = () => {
        const q = $('#aName').value.trim().toLowerCase(), box = $('#webSuggest');
        const show = q && webQ === q && web.length && !cleanDomain($('#aDomain').value);
        box.innerHTML = show ? `<span class="suggest-h">官网</span>` + web.map(([l, d], i) => `<button data-w="${i}">${favIcon({ name: l, domain: d })}${esc(d)}</button>`).join('') : '';
        $$('#webSuggest button').forEach(b => b.onclick = () => { $('#aDomain').value = web[b.dataset.w][1]; box.innerHTML = ''; hero(); });
      };
      const suggest = () => {
        const raw = $('#aName').value.trim(), q = raw.toLowerCase();
        const ALL = [...PRESETS, ...myApps()], names = new Set(ALL.map(p => p[0].toLowerCase()));
        const POOL = [...ALL, ...SITES.filter(p => !names.has(p[0].toLowerCase()))];
        const exact = POOL.find(p => p[0].toLowerCase() === q);
        if (exact) { if (!$('#aDomain').value) $('#aDomain').value = exact[1]; setCat(catOr(exact[2])); hero(); }
        const list = q && !exact ? POOL.filter(p => siteHit(p, q)).slice(0, 8) : [];
        const shown = new Set(list.map(p => p[0].toLowerCase())), seen = new Set();
        const apps = q && !exact && storeQ === q ? store.filter(r => { const n = storeName(r.trackName).toLowerCase(); if (shown.has(n) || shown.has(r.trackName.toLowerCase()) || seen.has(r.trackId)) return false; seen.add(r.trackId); return true; }) : [];
        $('#suggest').innerHTML = list.map(p => `<button data-k="${POOL.indexOf(p)}">${favIcon({ name: p[0], domain: p[1], icon: p[4] })}${esc(p[0])}</button>`).join('') +
          (apps.length ? `<span class="suggest-h">App Store</span>` + apps.map(r => `<button data-s="${store.indexOf(r)}"><span class="icon fav full"><img alt="" loading="lazy" decoding="async" width="64" height="64" src="${esc(r.artworkUrl100 || storeArt(r))}"></span>${esc(storeName(r.trackName))}</button>`).join('') : '');
        $$('#suggest button').forEach(b => b.onclick = () => b.dataset.s !== undefined ? applyStore(store[b.dataset.s]) : applyPreset(POOL[b.dataset.k]));
        // ask the App Store too (debounced; a newer query wins; offline just means presets only)
        clearTimeout(storeT);
        if (q && !exact && storeQ !== q) {
          const seq = ++storeSeq;
          storeT = setTimeout(() => storeSearch(raw).then(res => { if (seq !== storeSeq || !$('#suggest')) return; store = res; storeQ = q; suggest(); }).catch(() => {}), 350);
        } else if (!q || exact) storeSeq++;
        // nothing we know by that name and no domain yet: look up its official site (debounced, newest query wins)
        clearTimeout(webT);
        const need = q && !exact && !list.length && !cleanDomain($('#aDomain').value);
        if (need && webQ !== q) { const seq = ++webSeq; webT = setTimeout(() => siteLookup(raw).then(res => { if (seq !== webSeq || !$('#webSuggest')) return; web = res; webQ = q; webDraw(); }).catch(() => {}), 600); }
        else if (!need) webSeq++;
        webDraw();
      };
      $('#aName').addEventListener('input', () => { suggest(); hero(); });
      $('#aDomain').addEventListener('input', () => { hero(); webDraw(); });
      if (presetName) suggest();
      $('#saveAccount').onclick = () => {
        const name = $('#aName').value.trim();
        if (iconBusy) return toast('图标还在下载，稍等一下');
        if (!name) { const f = $('#nameField'); f.classList.remove('invalid'); void f.offsetWidth; f.classList.add('invalid'); $('#aName').focus(); toast('填一下名称'); return; }
        const data = { name, handle: $('#aHandle').value.trim(), domain: cleanDomain($('#aDomain').value), category: cat, identityIds: [...sel], notes: $('#aNotes').value.trim() };
        if (icon) data.icon = icon;   // no key at all when there's no custom icon, for older clients
        let id; rememberApp(data.name, data.domain, data.category, data.icon, !existing || existing.name.toLowerCase() !== name.toLowerCase());
        if (existing) { Object.assign(existing, data); if (!icon) delete existing.icon; delete existing.demo; id = existing.id; } else { id = uid(); state.accounts.push({ id, createdAt: Date.now(), ...data }); }
        save(); render(); showAccount(id); toast(existing ? '已保存' : `已添加 ${name}`);
      };
      if (!existing && !presetName && matchMedia('(hover:hover)').matches) $('#aName').focus({ preventScroll: true });
    }, 0);
  }

  // ---------- add by picking: tap the apps you use, then say which email or number ----------
  function pickApps(presetId, query = '') {
    const ALL = [...PRESETS, ...myApps()], MINE = PRESETS.length, BASE = ALL.length;   // SITES (search only), then App Store picks, are appended after BASE
    { const names = new Set(ALL.map(p => p[0].toLowerCase())); ALL.push(...SITES.filter(p => !names.has(p[0].toLowerCase()))); }
    const chosen = new Set(), handles = {}; let cat = '常用', q = query, open = -1;
    let store = [], storeQ = '', storeSeq = 0, storeT;   // App Store results for the current search
    const have = name => state.accounts.filter(x => x.name.toLowerCase() === name.toLowerCase()).length;
    let told = false;
    const gone = new Set(), mine = () => ALL.slice(MINE, BASE).some((p, i) => !gone.has(MINE + i));
    const cats = () => ['常用', ...(mine() ? ['我添加的'] : []), ...catList().filter(c => ALL.some((p, i) => catOr(p[2]) === c && !gone.has(i)))];
    const catsHtml = () => cats().map(c => `<button data-pc="${c}" class="${c === cat ? 'active' : ''}">${c}</button>`).join('');
    openSheet(`<div class="sheet-bar"><button data-close>取消</button><span class="t" id="pkTitle">选择网站或 App</span><button id="pkNext" disabled>下一步</button></div>
      <div class="pick-head">
        <div class="spot-field pk-field"><svg viewBox="0 0 24 24"><circle cx="11" cy="11" r="6.5"/><path d="m20 20-4-4"/></svg><input id="pkQ" placeholder="搜索，或直接输入名字" value="${esc(q)}" autocomplete="off" enterkeyhint="search"></div>
        <div class="filters pk-cats" id="pkCats">${catsHtml()}</div>
      </div>
      <div class="sheet-body"><div class="pick-grid" id="pkGrid"></div></div>`, { kind: 'form' });
    const draw = () => {
      const ql = q.trim().toLowerCase();
      let list = ql ? ALL.filter(p => siteHit(p, ql)).slice(0, 60)
        : cat === '常用' ? POPULAR.slice(0, 12).map(n => PRESETS.find(p => p[0] === n)).filter(Boolean)
        : cat === '我添加的' ? ALL.slice(MINE, BASE) : ALL.slice(0, BASE).filter(p => catOr(p[2]) === cat);
      list = list.filter(p => !gone.has(ALL.indexOf(p)));
      // App Store results for this search, minus apps already shown above
      const shown = new Set(list.map(p => p[0].toLowerCase()));
      const apps = ql && storeQ === ql ? store.map((r, i) => [r, i]).filter(([r]) => { const n = storeName(r.trackName).toLowerCase(); if (shown.has(n) || shown.has(r.trackName.toLowerCase())) return false; shown.add(n); return true; }) : [];
      menuOff();
      $('#pkCats').style.display = ql ? 'none' : '';
      const exact = ql && ALL.some(p => p[0].toLowerCase() === ql);
      $('#pkGrid').innerHTML = list.map(p => { const k = ALL.indexOf(p), h = have(p[0]); return `<button class="pk ${chosen.has(k) ? 'on' : ''} ${h ? 'had' : ''}" data-pk="${k}">${favIcon({ name: p[0], domain: p[1], icon: p[4] })}<span>${esc(p[0])}</span>${sub(k, h)}<i class="pk-tick">${ICON.check}</i></button>`; }).join('') +
        (ql && !exact ? `<button class="pk custom" data-pk-custom="${esc(q.trim())}"><span class="icon">${ICON.plus}</span><span>添加“${esc(q.trim())}”</span></button>` : '') +
        (!ql ? `<button class="pk custom" data-pk-custom=""><span class="icon">${ICON.edit}</span><span>手动添加</span></button>` : '') +
        (apps.length ? `<div class="pk-sec">${ICON.apple}App Store</div>` + apps.map(([r, i]) => `<button class="pk" data-pk-store="${i}"><span class="icon fav full"><img alt="" loading="lazy" decoding="async" width="64" height="64" src="${esc(r.artworkUrl100 || storeArt(r))}"></span><span>${esc(storeName(r.trackName))}</span><i class="pk-tick">${ICON.check}</i></button>`).join('') : '');
      // look the search up on the App Store (debounced), then draw again
      clearTimeout(storeT);
      if (ql && !exact && storeQ !== ql) {
        const seq = ++storeSeq, raw = q.trim();
        storeT = setTimeout(() => storeSearch(raw).then(res => { if (seq !== storeSeq || !$('#pkGrid')) return; store = res; storeQ = ql; draw(); }).catch(() => {}), 350);
      } else if (!ql || exact) storeSeq++;
      if (open >= 0) { const t = $(`#pkGrid [data-pk="${open}"]`); t ? expand(t, false) : (open = -1); }
    };
    const sub = (k, h) => handles[k] ? `<small class="hd-on">@${esc(handles[k])}</small>` : h ? `<small>已记 ${h} 个</small>` : '';
    const paintSub = (tile, k) => { const html = sub(k, have(ALL[k][0])); tile.querySelector('small')?.remove(); if (html) tile.querySelector('span:not(.icon)').insertAdjacentHTML('afterend', html); };
    // tapping a tile opens a small drawer under its row for the username
    // the drawer opens/closes without animating height: it is revealed with clip-path + opacity and the
    // rows under it slide by its height with transforms (FLIP), so no frame re-lays-out the grid
    const rowsBelow = x => {
      const grid = x.parentElement, cs = getComputedStyle(grid), cols = cs.gridTemplateColumns.split(' ').length;
      const shift = x.offsetHeight + parseFloat(getComputedStyle(x).marginTop) + parseFloat(cs.rowGap || 0);
      const out = []; for (let t = x.nextElementSibling; t && out.length < cols * 8; t = t.nextElementSibling) out.push(t);   // ~the rows on screen
      return { shift, out };
    };
    const shut = (anim = true) => {
      const x = $('#pkExp'); if (!x) return; x.removeAttribute('id');
      $$('#pkGrid .pk.open').forEach(t => t.classList.remove('open'));
      if (!anim) return x.remove();
      const { shift, out } = rowsBelow(x), ease = 'cubic-bezier(.4,0,.2,1)';
      const slides = out.map(t => t.animate([{ transform: 'none' }, { transform: `translateY(${-shift}px)` }], { duration: 260, easing: ease, fill: 'forwards' }));
      x.animate([{ opacity: 1, clipPath: 'inset(0 0 0 0)' }, { opacity: 0, clipPath: 'inset(0 0 100% 0)' }], { duration: 260, easing: ease, fill: 'forwards' })
        .onfinish = () => { x.remove(); slides.forEach(a => a.cancel()); };
    };
    const expand = (tile, anim = true) => {
      const grid = $('#pkGrid'), k = +tile.dataset.pk, p = ALL[k];
      $('#pkExp')?.remove();
      $$('#pkGrid .pk.open').forEach(t => t.classList.remove('open')); tile.classList.add('open');
      const tiles = [...grid.children].filter(t => !t.classList.contains('pk-exp')), i = tiles.indexOf(tile);
      const cols = getComputedStyle(grid).gridTemplateColumns.split(' ').length;
      const end = tiles[Math.min(Math.ceil((i + 1) / cols) * cols, tiles.length) - 1];
      const n = have(p[0]);
      const x = document.createElement('div'); x.id = 'pkExp'; x.className = 'pk-exp';
      x.style.setProperty('--ax', (tile.offsetLeft + tile.offsetWidth / 2) + 'px');
      x.innerHTML = `<div class="pk-exp-in">${favIcon({ name: p[0], domain: p[1], icon: p[4] })}<div class="pk-exp-f"><label>${esc(p[0])} 账号名</label><input id="pkHd" value="${esc(handles[k] || '')}" placeholder="${n ? `第 ${n + 1} 个账号，填用户名区分` : '用户名、昵称或 UID，选填'}" autocapitalize="off" autocorrect="off" spellcheck="false" enterkeyhint="done"></div><button class="pk-exp-x" id="pkHdOk">好</button></div>`;
      end.after(x);
      const inp = $('#pkHd');
      inp.oninput = () => { const v = inp.value.trim(); v ? handles[k] = v : delete handles[k]; paintSub(tile, k); };
      const done = () => { inp.blur(); open = -1; shut(); };
      inp.onkeydown = e => { if (e.key === 'Enter') done(); };
      $('#pkHdOk').onclick = e => { e.stopPropagation(); done(); };
      if (anim) {
        const { shift, out } = rowsBelow(x), ease = 'cubic-bezier(.2,.9,.25,1)';
        out.forEach(t => t.animate([{ transform: `translateY(${-shift}px)` }, { transform: 'none' }], { duration: 380, easing: ease }));
        x.animate([{ opacity: 0, clipPath: 'inset(0 0 100% 0)' }, { opacity: 1, clipPath: 'inset(0 0 0 0)' }], { duration: 380, easing: ease });
        x.firstChild.animate([{ transform: 'translateY(-10px) scale(.97)' }, { transform: 'none' }], { duration: 460, easing: 'cubic-bezier(.34,1.3,.64,1)' });
        setTimeout(() => { const body = $('.sheet-body', sheet); if (!body || !x.isConnected) return; const r = x.getBoundingClientRect(), br = body.getBoundingClientRect(); if (r.bottom > br.bottom - 8) body.scrollBy({ top: r.bottom - br.bottom + 24, behavior: 'smooth' }); }, 200);
      }
    };
    // long-press (or right-click) one of your own apps to take it off the list
    const menuOff = () => { const m = $('#pkMenu'); if (!m) return; m.id = ''; m.classList.remove('open'); setTimeout(() => m.remove(), 250); };
    const menuFor = tile => {
      const k = +tile.dataset.pk; if (k < MINE || k >= BASE || gone.has(k)) return;
      menuOff(); navigator.vibrate?.(8);
      const n = have(ALL[k][0]), r = tile.getBoundingClientRect(), m = document.createElement('div');
      m.className = 'icon-menu pk-menu'; m.id = 'pkMenu';
      m.innerHTML = `${n ? '<p>只会从这个列表移除，已记录的账号不受影响。</p>' : ''}<button class="destructive" data-rm><span>从列表移除</span><svg viewBox="0 0 24 24"><path d="M4 7h16M10 11v6M14 11v6M6 7l1 12.5a1.5 1.5 0 0 0 1.5 1.5h7a1.5 1.5 0 0 0 1.5-1.5L18 7M9 7V4.5h6V7"/></svg></button>`;
      m.style.left = Math.min(Math.max(r.left + r.width / 2, 122), innerWidth - 122) + 'px';
      document.body.appendChild(m);
      const below = r.bottom + 8 + m.offsetHeight < innerHeight - 8;
      m.style.top = (below ? r.bottom + 8 : r.top - 8 - m.offsetHeight) + 'px'; m.style.transformOrigin = below ? '50% 0' : '50% 100%';
      tile.animate([{ transform: 'scale(.92)' }, { transform: 'none' }], { duration: 320, easing: 'cubic-bezier(.34,1.45,.64,1)' });
      requestAnimationFrame(() => m.classList.add('open'));
      m.querySelector('[data-rm]').onclick = e => { e.stopPropagation(); menuOff(); removeApp(k); };
    };
    const removeApp = k => {
      forgetApp(ALL[k][0]); gone.add(k);
      if (chosen.has(k)) { chosen.delete(k); delete handles[k]; sync(); }
      if (open === k) open = -1;
      shut(false);
      const grid = $('#pkGrid'), tile = $(`#pkGrid [data-pk="${k}"]`);
      const after = () => {
        if (!mine() && cat === '我添加的') {   // nothing left of yours: the tab goes and 常用 takes over
          cat = '常用'; $('#pkCats').innerHTML = catsHtml(); draw();
          grid.animate([{ opacity: 0, transform: 'translateY(8px)' }, { opacity: 1, transform: 'none' }], { duration: 320, easing: 'cubic-bezier(.2,.9,.25,1)' });
          return;
        }
        if (!mine()) $('#pkCats').innerHTML = catsHtml();
        const tiles = [...grid.children], first = new Map(tiles.map(t => [t, t.getBoundingClientRect()]));
        tile?.remove();
        tiles.forEach(t => { if (!t.isConnected) return; const a = first.get(t), b = t.getBoundingClientRect(), dx = a.left - b.left, dy = a.top - b.top;
          if (dx || dy) t.animate([{ transform: `translate(${dx}px,${dy}px)` }, { transform: 'none' }], { duration: 360, easing: 'cubic-bezier(.2,.9,.25,1)' }); });
      };
      if (!tile) return after();
      tile.style.pointerEvents = 'none';
      tile.animate([{ opacity: 1, transform: 'none' }, { opacity: 0, transform: 'scale(.5)' }], { duration: 220, easing: 'cubic-bezier(.4,0,1,1)', fill: 'forwards' }).onfinish = after;
    };
    const sync = () => {
      const n = chosen.size, b = $('#pkNext');
      b.disabled = !n; b.textContent = n ? `下一步（${n}）` : '下一步';
      $('#pkTitle').textContent = n ? `已选 ${n} 个` : '选择网站或 App';
    };
    setTimeout(() => {
      draw();
      $('#pkQ').addEventListener('input', e => { q = e.target.value; draw(); });
      $('#pkCats').onclick = e => { const b = e.target.closest('[data-pc]'); if (!b) return; cat = b.dataset.pc; $$('#pkCats button').forEach(x => x.classList.toggle('active', x === b)); draw(); $('.sheet-body', sheet).scrollTop = 0; };
      let press, pressAt, pressed = false;
      const grid = $('#pkGrid'), cancelPress = () => { clearTimeout(press); press = 0; };
      grid.addEventListener('pointerdown', e => {
        cancelPress(); pressed = false; if (e.button > 0) return;
        const b = e.target.closest('[data-pk]'); if (!b || +b.dataset.pk < MINE || +b.dataset.pk >= BASE) return;
        pressAt = [e.clientX, e.clientY];
        press = setTimeout(() => { press = 0; pressed = true; menuFor(b); }, 500);
      });
      grid.addEventListener('pointermove', e => { if (press && Math.hypot(e.clientX - pressAt[0], e.clientY - pressAt[1]) > 10) cancelPress(); });
      ['pointerup', 'pointercancel', 'pointerleave'].forEach(t => grid.addEventListener(t, cancelPress));
      grid.addEventListener('contextmenu', e => {
        const b = e.target.closest('[data-pk]'); if (!b || +b.dataset.pk < MINE || +b.dataset.pk >= BASE) return;
        e.preventDefault(); if (pressed && $('#pkMenu')) return; cancelPress(); menuFor(b);
      });
      const offMenu = e => { if (!$('#pkGrid')) { document.removeEventListener('pointerdown', offMenu, true); return; } if (!e.target.closest('#pkMenu')) menuOff(); };
      document.addEventListener('pointerdown', offMenu, true);
      $('.sheet-body', sheet).addEventListener('scroll', menuOff, { passive: true });
      $('#pkGrid').onclick = e => {
        if (pressed) { pressed = false; return; }   // the long-press already opened the menu
        const c = e.target.closest('[data-pk-custom]');
        if (c) return accountForm(null, presetId, c.dataset.pkCustom);
        const st = e.target.closest('[data-pk-store]');
        if (st) {   // an App Store result becomes a pick like any preset; its icon downloads in the background
          const r = store[+st.dataset.pkStore]; if (!r) return;
          const name = storeName(r.trackName);
          let k = ALL.findIndex(p => p[0].toLowerCase() === name.toLowerCase());
          if (k < 0) { const p = [name, '', storeCat(r), '', '']; p.store = true; ALL.push(p); k = ALL.length - 1;
            storeIcon(storeArt(r)).catch(() => storeIcon(r.artworkUrl100)).then(v => { p[4] = v; if ($('#pkGrid')) { const t = $(`#pkGrid [data-pk="${k}"] .icon`); if (t) t.outerHTML = favIcon({ name: p[0], domain: p[1], icon: v }); } }).catch(() => {}); }
          if (!chosen.has(k)) { chosen.add(k); open = k; }
          sync(); draw();
          const t = $(`#pkGrid [data-pk="${k}"]`); if (t) { t.animate([{ transform: 'scale(.86)' }, { transform: 'none' }], { duration: 380, easing: 'cubic-bezier(.34,1.45,.64,1)' }); expand(t, true); }
          return;
        }
        const b = e.target.closest('[data-pk]'); if (!b) return;
        const k = +b.dataset.pk, h = have(ALL[k][0]);
        if (chosen.has(k) && open !== k) { open = k; expand(b); return; }   // selected but closed: reopen its drawer
        if (h && !chosen.has(k) && !told) { told = true; toast(`再记一个 ${ALL[k][0]} 账号，填个账号名区分`); }
        if (chosen.has(k)) { chosen.delete(k); delete handles[k]; open = -1; shut(); paintSub(b, k); }
        else { chosen.add(k); open = k; expand(b); }
        b.classList.toggle('on'); if (b.classList.contains('on')) b.animate([{ transform: 'scale(.86)' }, { transform: 'none' }], { duration: 380, easing: 'cubic-bezier(.34,1.45,.64,1)' });
        sync();
      };
      $('#pkNext').onclick = () => { if (!chosen.size) return; const ks = [...chosen]; pickIdentities(ks.map(k => ALL[k]), presetId, q, ks.map(k => handles[k] || '')); };
      if (q) $('#pkQ').focus();
    }, 0);
  }

  function pickIdentities(picks, presetId, q, hds = []) {
    // during the 操作演示 the identity is picked by hand, as a step of its own
    const sel = new Set(tourOn() ? [] : presetId && idById(presetId) ? [presetId] : cur() ? [cur().id] : []);
    const fakes = picks.map(p => ({ name: p[0], domain: p[1], icon: p[4] }));
    openSheet(`<div class="sheet-bar"><button id="pkBack">返回</button><span class="t">怎么登录</span><button id="pkSave">添加</button></div>
      <div class="sheet-body form">
        <div class="form-hero" style="--pc:${brand(fakes[0])}"><span class="pk-stack">${fakes.slice(0, 5).map(f => favIcon(f, 'lg')).join('')}</span><b>${picks.length === 1 ? esc(picks[0][0]) : `${esc(picks[0][0])} 等 ${picks.length} 个`}</b></div>
        <div id="idPicksWrap">${idPicksHtml(sel)}</div>
        <p class="hint">可以多选：比如用邮箱注册、再绑了手机号，或者用微信、QQ 登录。是 Apple ID 的邮箱会带 Apple 标记。</p>
        <div class="sec-title">账号名</div>
        <div class="group">${picks.map((p, k) => { const n = state.accounts.filter(x => x.name.toLowerCase() === p[0].toLowerCase()).length; return `<div class="field hd-field">${favIcon(fakes[k])}<input data-hd="${k}" value="${esc(hds[k] || '')}" placeholder="${n ? `第 ${n + 1} 个${esc(p[0])}账号，填用户名区分` : `${esc(p[0])}的用户名或昵称（选填）`}" autocapitalize="off" autocorrect="off" spellcheck="false"></div>`; }).join('')}</div>
        <p class="hint">同一个网站有好几个账号时，靠它区分。</p>
      </div>`, { kind: 'form' });
    setTimeout(() => {
      wirePicks(sel);
      $('#pkBack').onclick = () => pickApps(presetId, q);
      $('#pkSave').onclick = () => {
        const now = Date.now(), made = picks.map((p, k) => ({ id: uid(), createdAt: now + k, name: p[0], handle: ($(`[data-hd="${k}"]`)?.value || '').trim(), domain: p[1], category: catOr(p[2]), identityIds: [...sel], notes: '', ...(p[4] ? { icon: p[4] } : {}) }));
        picks.forEach(p => { if (p.store) rememberApp(p[0], p[1], p[2], p[4]); });
        state.accounts.push(...made); save(); render();
        if (made.length === 1) showAccount(made[0].id); else if (sel.size === 1) showIdentity([...sel][0]); else closeSheet();
        toast(made.length === 1 ? `已添加 ${made[0].name}` : `已添加 ${made.length} 个`);
      };
    }, 0);
  }

  function confirmSheet(title, text, label, fn, destructive = true) {
    openSheet(`<div class="sheet-body"><div class="alert"><h3>${esc(title)}</h3><p>${text}</p></div>
      <div class="alert-actions"><button class="${destructive ? 'destructive' : ''}" id="cOk" style="font-weight:600">${esc(label)}</button><button data-close>取消</button></div></div>`, { kind: 'confirm' });
    setTimeout(() => { $('#cOk').onclick = () => { closeSheet(); fn(); }; }, 0);
  }

  // ---------- card order ----------
  function orderSheet() {
    if (!state.identities.length) return toast('还没有邮箱或手机号');
    const kinds = [['email', '邮箱'], ['phone', '手机号'], ['login', lgGroup()]].filter(([k]) => state.identities.some(i => i.type === k));
    kinds.sort((a, b) => (b[0] === ui.kind) - (a[0] === ui.kind));
    const row = i => `<div class="ord" data-oid="${i.id}">
        <span class="ord-sw ${i.type === 'phone' ? 'sim' : ''}" style="--c:${ic(i)};--g:${skin(ic(i))}">${isESim(i) ? '<b class="esim-t">eSIM</b>' : idGlyph(i)}</span>
        <span class="ord-t"><b>${esc(ttl(i))}</b>${i.label ? `<small>${esc(display(i))}</small>` : ''}</span>
        <button class="ord-h" aria-label="拖动排序，可用上下方向键"><svg viewBox="0 0 24 24"><path d="M5 8h14M5 12h14M5 16h14"/></svg></button>
      </div>`;
    openSheet(`${bar('取消', '卡片顺序', '完成', 'id="saveOrder"')}
      <div class="sheet-body">
        <p class="hint" style="margin:2px 4px 0">按住右侧把手上下拖动。排在第一位的卡会在卡包里最先出现。</p>
        ${kinds.map(([k, n]) => `<div class="sec-title">${n}</div><div class="group ord-list" data-kind="${k}">${state.identities.filter(i => i.type === k).map(row).join('')}</div>`).join('')}
      </div>`, { kind: 'order' });
    setTimeout(() => {
      $$('.ord-list').forEach(dragList);
      $('#saveOrder').onclick = () => {
        const rank = new Map();
        $$('.ord-list').forEach(l => $$('.ord', l).forEach((r, k) => rank.set(r.dataset.oid, k)));
        const front = cur()?.id;
        const next = state.identities.map(i => ({ ...i, order: rank.get(i.id) ?? i.order }));
        const seq = a => a.map(i => i.id).join();
        const changed = seq(state.identities.filter(i => rank.has(i.id)).sort((a, b) => a.type.localeCompare(b.type) || rank.get(a.id) - rank.get(b.id))) !== seq(['email', 'login', 'phone'].flatMap(t => state.identities.filter(i => i.type === t))) ;
        closeSheet();
        if (!changed) return;
        snap();
        state.identities = next.sort((a, b) => (a.order ?? 1e9) - (b.order ?? 1e9));
        save(); setKind(ui.kind, front); render(); undoToast('顺序已更新');
      };
    }, 0);
  }
  // ---------- categories: add, rename, delete, drag to reorder ----------
  // every change is saved right away (with 撤销). back: where 完成 goes (the account form for 编辑分类…)
  function catSheet(back = null) {
    if (tourOn()) return toast('操作演示结束后再来调整分类');
    const counts = {}; state.accounts.forEach(a => counts[a.category] = (counts[a.category] || 0) + 1);
    const list = catList();
    const row = c => `<div class="ord cat-row" data-cn="${esc(c)}">
        <span class="ord-t"><b>${esc(c)}</b><small>${counts[c] || 0} 个 App</small></span>
        <button class="cat-act" data-cat-ren="${esc(c)}" aria-label="重命名">${ICON.edit}</button>
        <button class="cat-act del" data-cat-del="${esc(c)}" aria-label="删除">${ICON.trash}</button>
        <button class="ord-h" aria-label="拖动排序，可用上下方向键"><svg viewBox="0 0 24 24"><path d="M5 8h14M5 12h14M5 16h14"/></svg></button>
      </div>`;
    openSheet(`${bar('', '分类管理', '完成', 'id="catDone"')}
      <div class="sheet-body form">
        <div class="group ord-list" id="catList">${list.slice(0, -1).map(row).join('')}</div>
        <div class="group"><div class="ord cat-row cat-fixed"><span class="ord-t"><b>${OTHER}</b><small>${counts[OTHER] || 0} 个 App</small></span></div></div>
        <p class="hint">按住右侧把手上下拖动。排在前面的分类，在「全部 App」里也排在前面。「其他」不能改名或删除，总在最后。</p>
        <div class="sec-title">添加分类</div>
        <div class="group"><div class="field cat-new" id="catNewF"><input id="catNew" placeholder="分类名，最多 ${CAT_MAX} 个字" autocomplete="off" enterkeyhint="done"><button id="catAdd">添加</button></div></div>
        <p class="hint err" id="catErr" hidden></p>
      </div>`, { kind: 'cats', back });
    const again = () => catSheet(back);
    const fail = (f, msg) => { if (f) { f.classList.remove('invalid'); void f.offsetWidth; f.classList.add('invalid'); } const e = $('#catErr'); if (e) { e.textContent = msg; e.hidden = false; } };
    setTimeout(() => {
      const box = $('#catList'); dragList(box);
      box.addEventListener('ordchange', () => {
        snap(); state.categories = [...$$('.cat-row', box).map(r => r.dataset.cn), OTHER]; save(); render();
      });
      $('#catDone').onclick = () => back ? back() : closeSheet();
      const add = () => {
        const name = $('#catNew').value.trim(), bad = catProblem(name);
        if (bad) return fail($('#catNewF'), bad);
        const l = catList(); snap(); state.categories = [...l.slice(0, -1), name, OTHER]; save(); render(); again();
        undoToast(`已添加分类「${name}」`);
      };
      $('#catAdd').onclick = add;
      $('#catNew').onkeydown = e => { if (e.key === 'Enter') add(); };
      $$('[data-cat-ren]', box).forEach(b => b.onclick = () => {
        const c = b.dataset.catRen, t = b.closest('.cat-row').querySelector('.ord-t');
        t.innerHTML = `<input class="cat-ren" value="${esc(c)}" autocomplete="off" enterkeyhint="done" aria-label="新的分类名">`;
        const inp = t.querySelector('input'); inp.focus(); inp.select();
        let done = false;
        const commit = () => {
          if (done) return; const name = inp.value.trim();
          if (name === c) { done = true; return again(); }
          const bad = catProblem(name, c); if (bad) { fail(null, bad); inp.focus(); return; }
          done = true; renameCat(c, name); again();
        };
        inp.onkeydown = e => { if (e.key === 'Enter') commit(); if (e.key === 'Escape') { done = true; again(); } };
        inp.onblur = () => setTimeout(() => { if (!done && $('#catList')) { done = true; again(); } }, 150);
      });
      $$('[data-cat-del]', box).forEach(b => b.onclick = () => {
        const c = b.dataset.catDel, n = counts[c] || 0;
        openSheet(`<div class="sheet-body"><div class="alert"><h3>删除分类「${esc(c)}」？</h3><p>${n ? `其中的 ${n} 个 App 会移到「其他」。` : '这个分类里还没有 App。'}</p></div>
          <div class="alert-actions"><button class="destructive" id="cOk" style="font-weight:600">删除</button><button id="cNo">取消</button></div></div>`, { kind: 'confirm' });
        setTimeout(() => { $('#cOk').onclick = () => { deleteCat(c); again(); }; $('#cNo').onclick = again; }, 0);
      });
    }, 0);
  }
  function renameCat(from, to) {
    snap();
    state.categories = catList().map(c => c === from ? to : c);
    state.accounts.forEach(a => { if (a.category === from) a.category = to; });
    catRenames[from] = to; delete catRenames[to];
    // apps typed in by hand remember their category too
    const saved = readList('atlas.custom'); if (saved.some(t => t[2] === from)) localStorage.setItem('atlas.custom', JSON.stringify(saved.map(t => t[2] === from ? [t[0], t[1], to, ...t.slice(3)] : t)));
    if (ui.cat === from) ui.cat = to;
    save(); render(); undoToast(`已改名为「${to}」`);
  }
  function deleteCat(c) {
    if (c === OTHER) return;
    snap();
    state.categories = catList().filter(x => x !== c);
    state.accounts.forEach(a => { if (a.category === c) a.category = OTHER; });
    save(); render(); undoToast(`已删除分类「${c}」`);
  }
  function dragList(list) {
    const rows = () => $$('.ord', list);
    const move = (r, to) => {   // keyboard / programmatic move with a small FLIP
      const rs = rows(), from = rs.indexOf(r); to = Math.max(0, Math.min(rs.length - 1, to)); if (to === from) return;
      const before = new Map(rs.map(x => [x, x.getBoundingClientRect().top]));
      to > from ? rs[to].after(r) : rs[to].before(r);
      if (!calm()) rows().forEach(x => { const d = before.get(x) - x.getBoundingClientRect().top; if (d) x.animate([{ transform: `translateY(${d}px)` }, { transform: 'none' }], { duration: 260, easing: 'cubic-bezier(.32,.72,0,1)' }); });
    };
    list.addEventListener('keydown', e => {
      const h = e.target.closest('.ord-h'); if (!h || !/ArrowUp|ArrowDown/.test(e.key)) return;
      e.preventDefault(); const r = h.closest('.ord'), at = rows().indexOf(r); move(r, at + (e.key === 'ArrowUp' ? -1 : 1)); h.focus();
      if (rows().indexOf(r) !== at) list.dispatchEvent(new CustomEvent('ordchange'));
    });
    let busy = false;   // a drag or its settle is in progress; a second finger can't start another
    list.addEventListener('pointerdown', e => {
      const h = e.target.closest('.ord-h'); if (!h || e.button > 0 || busy) return;
      e.preventDefault(); busy = true;
      const r = h.closest('.ord'), rs = rows(), from = rs.indexOf(r);
      // real slot positions (rows can differ in height: with or without a second line)
      const tops = rs.map(x => x.offsetTop), hts = rs.map(x => x.offsetHeight), H = hts[from], y0 = e.clientY;
      const minDy = tops[0] - tops[from], maxDy = tops[rs.length - 1] + hts[rs.length - 1] - H - tops[from];
      const slotDy = t => t > from ? tops[t] + hts[t] - H - tops[from] : tops[t] - tops[from];
      let to = from, dy = 0, raf = 0;
      h.setPointerCapture(e.pointerId);
      list.classList.add('sorting'); r.classList.add('lift');
      const paint = () => { raf = 0; r.style.transform = `translate3d(0,${dy}px,0)`; };
      const mv = ev => {
        dy = Math.max(minDy, Math.min(maxDy, ev.clientY - y0));
        if (!raf) raf = requestAnimationFrame(paint);   // one write per frame, however fast the pointer reports
        const mid = tops[from] + dy + H / 2;
        let n = from;
        for (let k = from + 1; k < rs.length; k++) if (mid > tops[k] + hts[k] / 2) n = k;
        for (let k = from - 1; k >= 0; k--) if (mid < tops[k] + hts[k] / 2) n = k;
        if (n === to) return; to = n;
        if (navigator.vibrate) try { navigator.vibrate(4); } catch {}
        rs.forEach((x, k) => { if (x === r) return; const s = k > from && k <= to ? -H : k < from && k >= to ? H : 0; x.style.transform = s ? `translate3d(0,${s}px,0)` : ''; });
      };
      const up = () => {
        h.removeEventListener('pointermove', mv); h.removeEventListener('pointerup', up); h.removeEventListener('pointercancel', up);
        if (raf) { cancelAnimationFrame(raf); raf = 0; }
        // settle the lifted row into its slot, then commit the DOM order in one frame with transitions off,
        // so no row animates back from its old offset after it has moved in the DOM
        r.classList.remove('lift');
        r.style.transform = `translate3d(0,${slotDy(to)}px,0)`;
        const commit = () => {
          list.classList.add('ord-commit');
          rs.forEach(x => x.style.transform = '');
          if (to !== from) to > from ? rs[to].after(r) : rs[to].before(r);
          void list.offsetHeight;
          list.classList.remove('ord-commit', 'sorting');
          busy = false;
          if (to !== from) list.dispatchEvent(new CustomEvent('ordchange'));
        };
        if (calm()) return commit();
        let done = false;
        const onEnd = ev => { if (ev.target === r && ev.propertyName === 'transform') fin(); };
        const fin = () => { if (done) return; done = true; r.removeEventListener('transitionend', onEnd); commit(); };
        r.addEventListener('transitionend', onEnd);
        setTimeout(fin, 320);
      };
      h.addEventListener('pointermove', mv); h.addEventListener('pointerup', up); h.addEventListener('pointercancel', up);
    });
  }

  // ---------- spotlight ----------
  let spotItems = [], spotSel = -1;
  function openSpot() { $('#spotLayer').classList.add('show'); const i = $('#spotInput'); i.value = ''; renderSpot(''); setTimeout(() => i.focus(), 60); }
  const closeSpot = () => { $('#spotLayer').classList.remove('show'); $('#spotInput').blur(); };
  function hl(text, q) {
    const s = String(text); if (!q) return esc(s);
    const k = s.toLowerCase().indexOf(q.toLowerCase());
    return k < 0 ? esc(s) : esc(s.slice(0, k)) + '<mark>' + esc(s.slice(k, k + q.length)) + '</mark>' + esc(s.slice(k + q.length));
  }
  function renderSpot(q) {
    q = q.trim(); const ql = q.toLowerCase(), qd = q.replace(/\D/g, '');
    const accs = q ? state.accounts.filter(a => a.name.toLowerCase().includes(ql) || (a.domain || '').includes(ql) || (a.handle || '').toLowerCase().includes(ql)).slice(0, 8) : [];
    const ids = q ? state.identities.filter(i => i.value.toLowerCase().includes(ql) || (i.label || '').toLowerCase().includes(ql) || (qd.length >= 3 && i.value.replace(/\D/g, '').includes(qd))).slice(0, 6) : [];
    spotItems = [...accs.map(a => ['account', a.id]), ...ids.map(i => ['identity', i.id])]; spotSel = spotItems.length ? 0 : -1;
    const box = $('#spotResults');
    if (!q) { box.innerHTML = `<div class="spot-empty">输入网站名，看它用的是哪个邮箱。<br>输入邮箱或号码，看它绑定了哪些 App。</div>`; return; }
    if (!spotItems.length) { box.innerHTML = `<div class="spot-empty">没有找到“${esc(q)}”<br><button class="btn-filled" data-quick="${esc(q)}">添加“${esc(q)}”</button></div>`; return; }
    box.innerHTML =
      (accs.length ? `<div class="sec-title">网站与 App</div>${accs.map(a => reel(a).replace(`<span class="reel-title">${esc(a.name)}`, `<span class="reel-title">${hl(a.name, q)}`)).join('')}` : '') +
      (ids.length ? `<div class="sec-title">邮箱、手机号与社交账号</div><div class="group">${ids.map(i => `<button class="cell" data-identity="${i.id}">${idIcon(i)}<span class="cell-main"><span class="cell-title">${isShown(i) ? hl(i.value, q) : esc(display(i))}</span><span class="cell-sub">${esc(lbl(i.label || ''))}${i.label ? '，' : ''}${accountsOf(i.id).length} 个网站与 App</span></span>${ICON.chev}</button>`).join('')}</div>` : '');
    markSpot();
    $$('#spotResults .reel, #spotResults .cell').forEach((el, k) => el.animate([{ opacity: 0, transform: 'translateY(6px)' }, { opacity: 1, transform: 'none' }], { duration: 300, delay: k * 20, easing: 'ease-out', fill: 'backwards' }));
  }
  function markSpot() { $$('#spotResults .reel, #spotResults .cell').forEach((c, k) => c.classList.toggle('sel', k === spotSel)); }

  // ---------- import / export ----------
  // 2.6: a backup can be locked with a password. Same file on web, iOS and Android:
  //   {"atlasEncrypted":1,"app":"atlas","kdf":"PBKDF2-SHA256","iter":210000,"salt":b64(16 bytes),"iv":b64(12 bytes),"ct":b64(ciphertext || 16-byte tag)}
  //   key = PBKDF2-HMAC-SHA256(UTF-8 password, salt, iter, 32 bytes); AES-256-GCM; standard base64 with padding.
  //   The plaintext is exactly the plain backup file (UTF-8), so a decrypted backup imports like a plain one.
  const BackupCrypto = (() => {
    const ITER = 210000, enc = new TextEncoder(), dec = new TextDecoder();
    const b64 = buf => { const u = new Uint8Array(buf); let s = ''; for (let k = 0; k < u.length; k += 0x8000) s += String.fromCharCode(...u.subarray(k, k + 0x8000)); return btoa(s); };
    const unb64 = s => Uint8Array.from(atob(String(s).trim()), c => c.charCodeAt(0));
    async function key(pass, salt, iter, use) {
      const base = await crypto.subtle.importKey('raw', enc.encode(pass), 'PBKDF2', false, ['deriveKey']);
      return crypto.subtle.deriveKey({ name: 'PBKDF2', salt, iterations: iter, hash: 'SHA-256' }, base, { name: 'AES-GCM', length: 256 }, false, [use]);
    }
    const isEnvelope = o => !!o && typeof o === 'object' && !Array.isArray(o) && o.atlasEncrypted !== undefined;
    async function seal(text, pass) {
      const salt = crypto.getRandomValues(new Uint8Array(16)), iv = crypto.getRandomValues(new Uint8Array(12));
      const ct = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await key(pass, salt, ITER, 'encrypt'), enc.encode(text));
      return JSON.stringify({ atlasEncrypted: 1, app: 'atlas', kdf: 'PBKDF2-SHA256', iter: ITER, salt: b64(salt), iv: b64(iv), ct: b64(ct) }, null, 2);
    }
    // throws Error('format') for a broken / unknown file, Error('password') for a wrong password
    async function open(o, pass) {
      let salt, iv, ct;
      try { salt = unb64(o.salt); iv = unb64(o.iv); ct = unb64(o.ct); } catch { throw new Error('format'); }
      const iter = o.iter;
      if (o.atlasEncrypted !== 1 || o.kdf !== 'PBKDF2-SHA256' || !Number.isInteger(iter) || iter < 1000 || iter > 10000000 || salt.length < 8 || iv.length !== 12 || ct.length <= 16) throw new Error('format');
      let pt;
      try { pt = await crypto.subtle.decrypt({ name: 'AES-GCM', iv }, await key(pass, salt, iter, 'decrypt'), ct); } catch { throw new Error('password'); }
      return dec.decode(pt);
    }
    return { ITER, isEnvelope, seal, open };
  })();
  const backupText = () => JSON.stringify({ app: 'atlas', version: 1, exportedAt: new Date().toISOString(), identities: state.identities, accounts: state.accounts, ...(Array.isArray(state.categories) ? { categories: state.categories } : {}) }, null, 2);
  function saveBackupFile(text) {
    const name = `账号备份-${new Date().toISOString().slice(0, 10)}.json`;
    if (native) { native.postMessage({ file: name, text }); return; }
    const blob = new Blob([text], { type: 'application/json' });
    const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name; a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1500); toast('备份已导出');
  }
  // 导出备份: 「设置密码加密」 is on by default; turning it off exports the plain JSON as before
  function exportData() {
    openSheet(`${bar('取消', '导出备份', '导出', 'id="expGo"')}<div class="sheet-body form">
      <div class="group"><label class="cell chk-row"><span class="cell-main"><span class="cell-title">设置密码加密</span></span><input type="checkbox" id="expEnc" checked></label></div>
      <div id="expPwBox">
        <div class="sec-title">备份密码</div>
        <div class="group"><div class="field" id="expF1"><input id="expP1" type="password" placeholder="至少 4 位" autocomplete="new-password"></div><div class="field" id="expF2"><input id="expP2" type="password" placeholder="再输一次" autocomplete="new-password"></div></div>
        <p class="hint err" id="expErr" hidden></p>
        <p class="hint warn">忘记密码将无法恢复这份备份，我们也无法找回</p>
      </div>
      <p class="hint" id="expPlain" hidden>不加密的备份是明文 JSON，拿到文件的人能看到里面所有的邮箱和手机号。</p>
    </div>`, { kind: 'form' });
    setTimeout(() => {
      const paint = () => { const on = $('#expEnc').checked; $('#expPwBox').hidden = !on; $('#expPlain').hidden = on; };
      $('#expEnc').onchange = paint; paint();
      const fail = (id, msg) => { const f = $(id); f.classList.remove('invalid'); void f.offsetWidth; f.classList.add('invalid'); const e = $('#expErr'); e.textContent = msg; e.hidden = false; };
      const go = async () => {
        const btn = $('#expGo'); if (!btn || btn.disabled) return;
        if (!$('#expEnc').checked) { closeSheet(); saveBackupFile(backupText()); return; }
        const p1 = $('#expP1').value, p2 = $('#expP2').value;
        if (p1.length < 4) return fail('#expF1', '密码至少 4 位');
        if (p1 !== p2) return fail('#expF2', '两次输入的密码不一样');
        btn.disabled = true; btn.textContent = '加密中…';
        try { const text = await BackupCrypto.seal(backupText(), p1); closeSheet(); saveBackupFile(text); }
        catch { btn.disabled = false; btn.textContent = '导出'; toast('加密失败，这个浏览器可能不支持'); }
      };
      $('#expGo').onclick = go;
      $('#expP2').onkeydown = e => { if (e.key === 'Enter') go(); };
    }, 0);
  }
  function importData(file) {
    const r = new FileReader();
    r.onload = () => {
      let d;
      try { d = JSON.parse(r.result); } catch { return toast('这不是 Atlas 的备份文件'); }
      if (BackupCrypto.isEnvelope(d)) return askBackupPassword(d);
      importParsed(d);
    };
    r.readAsText(file);
  }
  // the existing import path: a plain backup object (straight from a plain file, or decrypted)
  function importParsed(d) {
    if (!d || !Array.isArray(d.identities) || !Array.isArray(d.accounts)) return toast('这不是 Atlas 的备份文件');
    const go = () => {
      saveRestorePoint('import');   // what it replaces can always be brought back from 更多
      snap(); state.identities = d.identities; state.accounts = d.accounts;
      // a backup without a list (older versions) keeps the categories you have
      if (Array.isArray(d.categories)) state.categories = d.categories.filter(c => typeof c === 'string');
      save(); setKind(ui.kind); render();
      undoToast(`已导入 ${d.identities.length} 个身份和 ${d.accounts.length} 个网站`);
    };
    if (state.identities.length || state.accounts.length) confirmSheet('导入备份？', `导入会替换现在的 ${state.identities.length} 个身份和 ${state.accounts.length} 个网站与 App。替换前的数据会先存一份，可以在「更多」里恢复。`, '导入', go, false);
    else go();
  }
  // an encrypted backup: ask for its password; a wrong one can be tried again
  function askBackupPassword(env) {
    openSheet(`${bar('取消', '加密的备份', '解锁', 'id="impGo"')}<div class="sheet-body form">
      <p class="hint" style="margin-top:18px">这份备份设置了密码，输入导出时设的密码。</p>
      <div class="group" style="margin-top:10px"><div class="field" id="impF"><input id="impP" type="password" placeholder="备份密码" autocomplete="current-password"></div></div>
      <p class="hint err" id="impErr" hidden></p>
    </div>`, { kind: 'form' });
    setTimeout(() => {
      const go = async () => {
        const btn = $('#impGo'); if (!btn || btn.disabled) return;
        const pw = $('#impP').value; if (!pw) return;
        btn.disabled = true; btn.textContent = '解锁中…';
        let text;
        try { text = await BackupCrypto.open(env, pw); }
        catch (e) {
          btn.disabled = false; btn.textContent = '解锁';
          if (e.message !== 'password') { closeSheet(); return toast('这不是 Atlas 的备份文件'); }
          const f = $('#impF'); f.classList.remove('invalid'); void f.offsetWidth; f.classList.add('invalid');
          const er = $('#impErr'); er.textContent = '密码错误'; er.hidden = false; $('#impP').select(); return;
        }
        let d; try { d = JSON.parse(text); } catch { closeSheet(); return toast('这不是 Atlas 的备份文件'); }
        closeSheet(); importParsed(d);
      };
      $('#impGo').onclick = go;
      $('#impP').onkeydown = e => { if (e.key === 'Enter') go(); };
      $('#impP').focus();
    }, 0);
  }

  // ---------- 2.5: eye, copying an account value ----------
  function toggleReveal(id) {
    ui.revealed.has(id) ? ui.revealed.delete(id) : ui.revealed.add(id);
    const i = idById(id), on = ui.revealed.has(id);
    $$(`[data-eye="${id}"]`).forEach(el => { el.innerHTML = on ? ICON.eyeOff : ICON.eye; el.setAttribute('aria-label', on ? '隐藏' : '显示'); const v = el.parentElement.querySelector('.wc-v'); if (v && i) v.textContent = display(i); });
  }
  // leaving the page masks every value again
  document.addEventListener('visibilitychange', () => { if (document.hidden && ui.revealed.size) { ui.revealed.clear(); render(); refreshSheet(); } });
  let clipTimer = 0;
  async function copySecret(i) {
    try { await navigator.clipboard.writeText(i.value); } catch { return toast('复制失败'); }
    toast(`已复制 ${maskValue(i)} · 60 秒后自动清除`);
    clearTimeout(clipTimer); const v = i.value;
    // best effort: browsers only let a page read the clipboard with permission, so it is cleared only when
    // it can be checked that it still holds this value
    clipTimer = setTimeout(async () => {
      try {
        const p = await navigator.permissions?.query({ name: 'clipboard-read' });
        if (p && p.state === 'granted' && await navigator.clipboard.readText() === v) await navigator.clipboard.writeText('');
      } catch {}
    }, 60000);
  }
  function copyAccount(a) {
    const ids = a.identityIds.map(idById).filter(Boolean);
    if (!ids.length) return;
    if (ids.length === 1) return copySecret(ids[0]);
    openSheet(`<div class="sheet-body"><div class="alert"><h3>复制哪个账号？</h3><p>${esc(a.name)} 关联了 ${ids.length} 个身份</p></div>
      <div class="group">${ids.map(i => `<button class="cell" data-copy-pick="${i.id}" data-acc="${a.id}">${idIcon(i)}<span class="cell-main"><span class="cell-title">${esc(maskValue(i))}</span><span class="cell-sub">${esc(typeName(i))}${i.label ? ' · ' + esc(lbl(i.label)) : ''}</span></span>${ICON.copy}</button>`).join('')}</div>
      <div class="alert-actions"><button data-acc-back="${a.id}">取消</button></div></div>`, { kind: 'confirm' });
  }

  // ---------- events ----------
  document.addEventListener('click', e => {
    const eye = e.target.closest('[data-eye]');
    if (eye) { e.preventDefault(); e.stopPropagation(); return toggleReveal(eye.dataset.eye); }
    const menu = $('#menu');
    if (!e.target.closest('#menu,#menuBtn')) menu.classList.remove('open');
    const addMenu = $('#addMenu');
    if (!e.target.closest('#addMenu,#addBtn')) addMenu.classList.remove('open');
    if (!e.target.closest('#ctxMenu')) closeCtx();
    const t = e.target.closest('button,a,[data-account],[data-identity]'); if (!t) return;
    const d = t.dataset;
    if (d.ctxCopy) { closeCtx(); const a = accById(d.ctxCopy); if (a?.handle) navigator.clipboard.writeText(a.handle).then(() => toast('已复制账号名'), () => toast('复制失败')); return; }
    if (t.closest('#ctxMenu')) closeCtx();
    if (t.classList.contains('round')) tapFx(t);
    if (t.id === 'menuBtn') { addMenu.classList.remove('open'); return menu.classList.toggle('open'); }
    // + asks what to add (identity or site / App); the 操作演示 still goes straight to the picker
    if (t.id === 'addBtn') { menu.classList.remove('open'); if (!tourOn()) { placeAddMenu(); return addMenu.classList.toggle('open'); } return setTimeout(() => pickApps(ui.tab === 'home' ? cur()?.id : null), calm() ? 0 : 110); }
    if (d.add) { addMenu.classList.remove('open'); return d.add === 'identity' ? identityForm(null, ui.kind) : pickApps(ui.tab === 'home' ? cur()?.id : null); }
    if (d.kind) return switchKind(d.kind);
    if (t.id === 'gridAdd') return pickApps(cur()?.id);
    if (t.id === 'openSearch') return setTimeout(openSpot, calm() ? 0 : 110);
    if (t.id === 'spotCancel') return closeSpot();
    if (d.act) {
      menu.classList.remove('open');
      if (d.act === 'mask') { ui.mask = !ui.mask; ui.revealed.clear(); localStorage.setItem('atlas.mask', ui.mask ? '1' : '0'); render(); refreshSheet(); toast(ui.mask ? '账号已默认隐藏，点卡片上的眼睛可临时显示' : '账号已显示'); }
      if (d.act === 'hideNames') { ui.hideNames = !ui.hideNames; localStorage.setItem('atlas.hideNames', ui.hideNames ? '1' : '0'); render(); refreshSheet(); toast(ui.hideNames ? '用户名已隐藏' : '用户名已显示'); }
      if (d.act === 'theme') setTheme(document.documentElement.dataset.theme === 'light' ? 'dark' : 'light', t);
      if (d.act === 'sync') syncSheet();
      if (d.act === 'order') orderSheet();
      if (d.act === 'cats') catSheet();
      if (d.act === 'export') exportData();
      if (d.act === 'import') $('#fileInput').click();
      if (d.act === 'download') window.open('https://wwbsj.lanzoup.com/b01i61dn1a', '_blank', 'noopener');
      if (d.act === 'repo') window.open('https://github.com/Ckxkx/account-atlas', '_blank', 'noopener');
      if (d.act === 'demo') askDemo();
      if (d.act === 'tour') Tour.start(false);
      if (d.act === 'share') shareSheet();
      if (d.act === 'year') openYearReport();
      if (d.act === 'restore') { const r = readRestore(); if (r) confirmSheet(RESTORE_TITLE[r.why] || '恢复数据', '会把数据换回那时的样子。现在的数据也会先存一份，可以再换回来。', '恢复', restoreData, false); }
      if (d.act === 'demoClear') clearDemo();
      if (d.act === 'wipe') confirmSheet('清空全部数据？', Sync.on ? '所有邮箱、手机号和网站记录都会删除，开了同步的其他设备也会一起清空。建议先导出备份。' : '所有邮箱、手机号和网站记录都会从这台设备上删除。建议先导出备份。', '清空全部数据', () => { saveRestorePoint('wipe'); snap(); state.identities = []; state.accounts = []; save(); render(); undoToast('已清空，可在「更多」里恢复'); });
      return;
    }
    if (t.closest('#tabbar')) return setTab(d.tab);
    if (d.cat) { ui.cat = d.cat; renderSites(); return; }
    if (d.close !== undefined || d.sheetLeft !== undefined) {
      if (d.sheetLeft !== undefined && !t.textContent.trim()) return;
      return closeSheet();
    }
    if (d.new === 'identity') return identityForm(null, d.type);
    if (d.new === 'account') return pickApps(d.preset);
    if (d.quick !== undefined) { closeSpot(); return pickApps(null, d.quick); }
    if (d.copyId) { const i = idById(d.copyId); if (i) copySecret(i); return; }
    if (d.copyAcc) { const a = accById(d.copyAcc); if (a) copyAccount(a); return; }
    if (d.copyPick) { const i = idById(d.copyPick); if (i) copySecret(i); return showAccount(d.acc); }
    if (d.accBack) return showAccount(d.accBack);
    if (d.newBound) return identityForm(null, 'login', d.newBound);
    if (d.editIdentity) return identityForm(idById(d.editIdentity));
    if (d.editAccount) return accountForm(accById(d.editAccount));
    if (d.delIdentity) {
      const i = idById(d.delIdentity), n = accountsOf(i.id).length;
      return confirmSheet(`删除 ${display(i)}？`, n ? `它会从 ${n} 个网站与 App 的记录里移除，这些网站本身会保留。` : '删除后几秒内可以撤销。', '删除', () => {
        snap(); state.identities = state.identities.filter(x => x.id !== i.id); state.accounts.forEach(a => a.identityIds = a.identityIds.filter(x => x !== i.id)); state.identities.forEach(x => { if (bindIds(x).includes(i.id)) setBinds(x, bindIds(x).filter(y => y !== i.id)); }); save(); render(); undoToast('已删除');
      });
    }
    if (d.delAccount) {
      const a = accById(d.delAccount);
      return confirmSheet(`删除 ${a.name}？`, '只删除这条记录，不影响你在那个网站上的账号。', '删除', () => { snap(); state.accounts = state.accounts.filter(x => x.id !== a.id); save(); render(); undoToast('已删除'); });
    }
    if (d.account) { if ($('#spotLayer').classList.contains('show')) closeSpot(); return showAccount(d.account); }
    if (d.identity) {
      if ($('#spotLayer').classList.contains('show')) closeSpot();
      // tapping a side card in the wallet brings it to the front first
      const w = t.closest('#wallet');
      if (w) { const k = $$('.wcard', w).indexOf(t); if (k !== ui.active) { centerCard(w, t); return; } }
      return showIdentity(d.identity);
    }
  });

  $('#scrim').onclick = closeSheet;
  $('#fileInput').onchange = e => { const f = e.target.files[0]; if (f) importData(f); e.target.value = ''; };
  $('#spotInput').addEventListener('input', e => renderSpot(e.target.value));
  $('#spotInput').addEventListener('keydown', e => {
    if (e.key === 'ArrowDown' && spotItems.length) { spotSel = Math.min(spotItems.length - 1, spotSel + 1); markSpot(); e.preventDefault(); }
    if (e.key === 'ArrowUp' && spotItems.length) { spotSel = Math.max(0, spotSel - 1); markSpot(); e.preventDefault(); }
    if (e.key === 'Enter') { const it = spotItems[spotSel]; if (it) { closeSpot(); it[0] === 'account' ? showAccount(it[1]) : showIdentity(it[1]); } else $('[data-quick]')?.click(); }
  });
  document.addEventListener('keydown', e => {
    const typing = /INPUT|TEXTAREA/.test(document.activeElement?.tagName);
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); openSpot(); }
    else if (e.key === '/' && !typing) { e.preventDefault(); openSpot(); }
    else if (e.key === 'Escape') { if ($('#spotLayer').classList.contains('show')) closeSpot(); else closeSheet(); $('#menu').classList.remove('open'); $('#addMenu').classList.remove('open'); }
    else if (!typing && ui.tab === 'home' && (e.key === 'ArrowRight' || e.key === 'ArrowLeft')) {
      const w = $('#wallet'), cards = $$('.wcard', w), c = cards[Math.max(0, Math.min(cards.length - 1, ui.active + (e.key === 'ArrowRight' ? 1 : -1)))];
      if (c) centerCard(w, c);
    }
  });
  {
    const w = $('#wallet');
    // will-change only while the cards are moving; scrollend (or 140 ms of quiet) ends it
    w.addEventListener('scroll', () => {
      if (!moving) { moving = true; w.classList.add('moving'); }
      clearTimeout(settleT); settleT = setTimeout(walletSettled, 140);
      if (!rafCF) rafCF = requestAnimationFrame(coverflow);
    }, { passive: true });
    w.addEventListener('scrollend', walletSettled, { passive: true });
    if (window.ResizeObserver) new ResizeObserver(() => { if (geo) geo.ok = false; if (!rafCF) rafCF = requestAnimationFrame(coverflow); }).observe(w);
  }
  const top = $('#top');
  let topOn = false, rafTop = 0;
  addEventListener('scroll', () => {
    if (rafTop) return;
    rafTop = requestAnimationFrame(() => { rafTop = 0; const on = scrollY > 30; if (on !== topOn) top.classList.toggle('scrolled', topOn = on); });
  }, { passive: true });
  // the + popover hangs off the + button itself (wherever the header puts it), also after a resize or scroll
  function placeAddMenu() {
    const m = $('#addMenu'), b = $('#addBtn'); if (!m || !b) return;
    const r = b.getBoundingClientRect();
    m.style.position = 'fixed';
    m.style.top = `${Math.round(r.bottom + 8)}px`;
    m.style.right = `${Math.max(8, Math.round(document.documentElement.clientWidth - r.right))}px`;
  }
  addEventListener('resize', () => { if ($('#addMenu').classList.contains('open')) placeAddMenu(); closeCtx(); });
  addEventListener('scroll', () => { if ($('#addMenu').classList.contains('open')) placeAddMenu(); closeCtx(); }, { passive: true });

  // 全部 App rows: right-click / long-press for 复制账号名 / 编辑 / 删除 (删除 asks first and keeps 撤销)
  function closeCtx() { const m = $('#ctxMenu'); if (m) m.classList.remove('open'); }
  document.addEventListener('contextmenu', e => {
    const row = e.target.closest('#siteList .reel[data-account]'); if (!row) return;
    const a = accById(row.dataset.account); if (!a) return;
    e.preventDefault();
    let m = $('#ctxMenu');
    if (!m) { m = document.createElement('div'); m.className = 'menu ctx-menu'; m.id = 'ctxMenu'; m.setAttribute('role', 'menu'); document.body.appendChild(m); }
    m.innerHTML = (a.handle ? `<button data-ctx-copy="${a.id}">复制账号名</button>` : '') +
      `<button data-edit-account="${a.id}">编辑</button><button class="destructive" data-del-account="${a.id}">删除</button>`;
    const w = 200, h = m.children.length * 46;
    m.style.left = `${Math.min(e.clientX, innerWidth - w - 8)}px`;
    m.style.top = `${Math.min(e.clientY, innerHeight - h - 8)}px`;
    requestAnimationFrame(() => m.classList.add('open'));
  });
  addEventListener('resize', () => { Graph.resize(); if (geo) geo.ok = false; if (!rafCF) rafCF = requestAnimationFrame(coverflow); });

  // ---------- relationship map: identities on the left, apps on the right, threads between ----------
  const Graph = (() => {
    let sel = null, zoom = false, running = false, drawn = false, built = '', pre = 0, members = new Map(), lay = null, geo = null, raf = 0, tap = null, pend = 0;
    // the same geometry as the iOS / Android map (MapView.swift, MapScreen.kt): cards stacked from the top in
    // their groups (邮箱, 手机号, 微信 / QQ) with a label above each, app tiles stacked on the right, threads between
    const CARD = 64, CGAP = 12, APP = 46, AGAP = 8, GROUP = 30, TOP = 22, IN = 16, DBL = 320;
    // one node per distinct email / phone (and 微信 / QQ): duplicates that weren't merged share it
    const nodeAccs = ids => state.accounts.filter(a => a.identityIds.some(x => ids.includes(x))).sort((a, b) => zh(a.name, b.name));
    function layout() {
      const TR = t => KINDS.indexOf(t);
      // a stable sort keeps the order within a group the way the wallet has it
      const all = state.identities.filter(i => TR(i.type) >= 0).map((i, k) => [i, k]).sort((p, q) => TR(p[0].type) - TR(q[0].type) || p[1] - q[1]).map(x => x[0]);
      const byKey = new Map(), ids = [], at = new Map();
      for (const i of all) { const k = idKey(i) || i.id; if (!byKey.has(k)) { byKey.set(k, [i]); ids.push(i); } else byKey.get(k).push(i); }
      members = new Map(ids.map(i => [i.id, byKey.get(idKey(i) || i.id).map(x => x.id)]));
      ids.forEach((i, k) => members.get(i.id).forEach(x => at.set(x, k)));
      const idx = id => at.has(id) ? at.get(id) : -1;
      const first = a => { const ks = a.identityIds.map(idx).filter(k => k >= 0); return ks.length ? Math.min(...ks) : 1e3; };
      // apps follow the first card they belong to, so threads cross as little as possible
      const apps = state.accounts.slice().sort((a, b) => first(a) - first(b) || zh(a.name, b.name));
      const ay = {}; apps.forEach((a, k) => ay[a.id] = TOP + k * (APP + AGAP));
      let gaps = 0; const brk = new Set();
      const pos = ids.map((i, k) => { if (k && i.type !== ids[k - 1].type) { gaps += GROUP; brk.add(k); } return { i, ids: members.get(i.id), y: TOP + k * (CARD + CGAP) + gaps }; });
      const H = Math.max(pos.length ? pos[pos.length - 1].y + CARD : 0, apps.length ? ay[apps[apps.length - 1].id] + APP : 0, 120) + 10;
      return { apps, ay, pos, H, brk };
    }
    // a card picked with one tap: its Apps move together into the right column next to it (as close to the
    // card's height as the column allows), the rest keep their order around them. Same rule as MapLayout.arrange
    // (iOS) and MapModel.arrange (Android).
    function arrange(apps, linked, cy) {
      const on = apps.filter(a => linked.has(a.id)), off = apps.filter(a => !linked.has(a.id)), k = on.length, P = APP + AGAP;
      const s = Math.max(0, Math.min(apps.length - k, Math.round((cy - TOP - (k * P - AGAP) / 2) / P)));
      return [...off.slice(0, s), ...on, ...off.slice(s)];
    }
    const kindName = t => t === 'phone' ? '手机号' : t === 'login' ? lgGroup() : '邮箱';
    function render() {
      const box = $('#mapBox'); if (!box) return;
      const n = state.accounts.length, multi = state.accounts.filter(a => a.identityIds.length > 1).length;
      $('#graphSummary').textContent = n ? `${state.identities.length} 个身份，${n} 个网站与 App` + (multi ? `，${multi} 个绑了不止一个` : '') : '';
      if (!state.identities.length || !n) { sel = null; zoom = false; lay = null; box.classList.remove('focus', 'zoom'); box.style.height = ''; box.innerHTML = `<div class="empty"><h3>还没有可以连线的</h3><p>添加一个邮箱或手机号，再给它记几个网站，这里就会连起来。</p><button class="btn-filled" data-new="${state.identities.length ? 'account' : 'identity'}">${state.identities.length ? '添加网站或 App' : '添加邮箱或手机号'}</button></div>`; return; }
      lay = layout(); const { apps, ay, pos, brk } = lay;
      // the focus never outlives its node: a delete (from this map's detail sheet or anywhere else) used to keep
      // it on the gone id, so every card and thread stayed dimmed until a reload. A duplicate moves to its node.
      // An App focus ('a:<id>') goes when its App does.
      if (sel?.startsWith('a:')) { if (!state.accounts.some(a => 'a:' + a.id === sel)) sel = null; }
      else if (sel && !members.has(sel)) sel = [...members].find(([, g]) => g.includes(sel))?.[0] || null;
      if (!sel || sel.startsWith('a:')) zoom = false;
      const W = box.clientWidth || 360, L = Math.round(Math.min(160, W * .42)), AW = Math.round(Math.min(W * .4, 280)), R = W - IN - AW;
      geo = { L, R };
      const paths = [];
      for (const p of pos) for (const a of nodeAccs(p.ids)) paths.push(`<path data-i="${p.i.id}" data-a="${a.id}" style="--c:${ic(p.i)}"/>`);
      box.innerHTML = `<svg class="threads" viewBox="0 0 ${W} ${lay.H}" style="width:${W}px;height:${lay.H}px" aria-hidden="true">${paths.join('')}</svg>
        ${pos.map((p, k) => (k === 0 || brk.has(k)) ? `<span class="mgroup" data-g="${p.i.id}" data-t="${p.i.type}" style="top:${k ? p.y - 22 : 0}px">${kindName(p.i.type)}</span>` : '').join('')}
        <button class="mback" data-map-back aria-label="返回完整关系图"><svg viewBox="0 0 24 24"><path d="M6 6l12 12M18 6 6 18"/></svg>关闭</button>
        ${pos.map(p => { const c = nodeAccs(p.ids).length, ap = p.ids.some(x => idById(x)?.apple === true), bt = p.i.type === 'login' ? bindTag(p.i) : '';
          // bindings (微信 → 手机号) are not threads: a small tag on the node says which number, the detail says the rest
          return `<button class="mcard${p.i.type === 'phone' ? ' sim' : ''}" data-map-identity="${p.i.id}" style="top:${p.y}px;left:${IN}px;width:${L}px;--c:${ic(p.i)};--g:${skin(ic(p.i))}"><span class="mk">${idGlyph(p.i)}<b>${c}</b>${ap ? `<em class="mtag apple" aria-label="Apple ID">${ICON.apple}</em>` : ''}${bt ? `<em class="mtag">${esc(bt)}</em>` : ''}</span><span class="mv">${esc(ttl(p.i))}</span>${p.i.label ? `<span class="ms">${esc(display(p.i))}</span>` : ''}</button>`; }).join('')}
        ${apps.map(a => `<button class="mapp ${a.identityIds.length ? '' : 'loose'}" data-map-app="${a.id}" style="top:${ay[a.id]}px;left:${R}px;width:${AW}px">${favIcon(a)}<span class="mn">${esc(a.name)}${handle(a)}</span></button>`).join('')}`;
      // every node remembers where it is drawn (_y) so a reorder can glide it from there
      $$('.mcard,.mapp,.mgroup', box).forEach(e => e._y = parseFloat(e.style.top));
      const card = new Map($$('.mcard', box).map(e => [e.dataset.mapIdentity, e])), tile = new Map($$('.mapp', box).map(e => [e.dataset.mapApp, e]));
      $$('.threads path', box).forEach(p => { p._c = card.get(p.dataset.i); p._t = tile.get(p.dataset.a); });
      built = dataVer + ':' + W;
      apply(false); if (running) draw();
    }
    // lengths are measured once per path (geometry only) and cached for revisits
    function draw() {
      if (drawn) return; drawn = true;
      // wait two frames so the tab is actually visible (content-visibility) before the threads start drawing
      const ps = $$('#mapBox .threads path');
      ps.forEach(p => { const len = p._len || (p._len = Math.ceil(p.getTotalLength()) + 2); p.style.strokeDasharray = `${len}px ${len}px`; p.style.strokeDashoffset = `${len}px`; });   // hidden until the draw starts, no flash
      requestAnimationFrame(() => requestAnimationFrame(() => { ps.forEach((p, k) => { const len = p._len; p.style.strokeDasharray = p.style.strokeDashoffset = ''; if (!running) return; p.animate([{ strokeDasharray: `${len}px ${len}px`, strokeDashoffset: `${len}px` }, { strokeDasharray: `${len}px ${len}px`, strokeDashoffset: '0px' }], { duration: 700, delay: 60 + Math.min(k, 20) * 18, easing: 'cubic-bezier(.32,.72,0,1)', fill: 'backwards' }); }); }));
    }
    // a thread from the card's right edge to the tile's left edge, wherever both are drawn right now
    function thread(p) {
      if (!p._c || !p._t) return;
      const y1 = p._c._y + CARD / 2, y2 = p._t._y + APP / 2, x1 = IN + geo.L, mx = (x1 + geo.R) / 2;
      p.setAttribute('d', `M${x1} ${y1.toFixed(1)}C${mx} ${y1.toFixed(1)} ${mx} ${y2.toFixed(1)} ${geo.R} ${y2.toFixed(1)}`);
      p._len = 0;   // measured again on the next draw-in
    }
    // where every node goes for the current focus: one tap on a card pulls its Apps next to it, a double tap
    // (zoom) shows only that card and its Apps, from the top
    function targets() {
      const { apps, ay, pos, H } = lay, y = new Map(), gone = new Set();
      pos.forEach(p => y.set(p.i.id, p.y)); apps.forEach(a => y.set('a:' + a.id, ay[a.id]));
      const p0 = sel && !sel.startsWith('a:') ? pos.find(p => p.i.id === sel) : null;
      if (!p0) return { y, gone, H, labels: null };
      const linked = new Set(nodeAccs(p0.ids).map(a => a.id));
      if (!zoom) {
        arrange(apps, linked, p0.y + CARD / 2).forEach((a, k) => y.set('a:' + a.id, TOP + k * (APP + AGAP)));
        return { y, gone, H, labels: null };
      }
      pos.forEach(p => { if (p !== p0) gone.add(p.i.id); });
      y.set(p0.i.id, TOP);
      let k = 0; apps.forEach(a => { if (linked.has(a.id)) y.set('a:' + a.id, TOP + k++ * (APP + AGAP)); else gone.add('a:' + a.id); });
      return { y, gone, H: Math.max(TOP + CARD, TOP + k * (APP + AGAP) - AGAP, 120) + 10, labels: p0.i.type };
    }
    // one focus at a time: a card (its node id) or an App ('a:<id>'). The focused node is .on (scaled), the
    // nodes it is threaded to are .lit (full opacity), everything else dims. Nodes glide to their new rows and
    // the threads follow them frame by frame (an SVG path's d can't be a CSS transition in Safari).
    function apply(anim = true) {
      const box = $('#mapBox'); if (!box || !lay) return;
      box.classList.toggle('focus', !!sel); box.classList.toggle('zoom', zoom);
      const app = sel?.startsWith('a:') ? sel.slice(2) : null, acc = app && state.accounts.find(a => a.id === app);
      const linked = new Set(app ? [] : sel ? nodeAccs(members.get(sel) || [sel]).map(a => a.id) : []);
      const cards = new Set(acc ? [...members].filter(([, g]) => acc.identityIds.some(x => g.includes(x))).map(([n]) => n) : []);
      const ps = $$('.threads path', box);
      ps.forEach(p => p.classList.toggle('on', app ? p.dataset.a === app : p.dataset.i === sel));
      $$('.mcard', box).forEach(c => { c.classList.toggle('on', c.dataset.mapIdentity === sel); c.classList.toggle('lit', cards.has(c.dataset.mapIdentity)); });
      $$('.mapp', box).forEach(c => { c.classList.toggle('on', c.dataset.mapApp === app); c.classList.toggle('lit', linked.has(c.dataset.mapApp)); });
      const t = targets(), moves = [];
      const key = e => e.dataset.mapIdentity || (e.dataset.mapApp ? 'a:' + e.dataset.mapApp : null);
      // hidden nodes fade where they are, then leave the layout (display:none) so the page doesn't keep their height
      const hide = (e, off) => {
        if (off) { e.classList.add('gone'); clearTimeout(e._h); e._h = setTimeout(() => { if (e.classList.contains('gone')) e.style.display = 'none'; }, anim && !calm() ? 320 : 0); }
        else if (e.classList.contains('gone') || e.style.display) { clearTimeout(e._h); e.style.display = ''; if (anim) void e.offsetWidth; e.classList.remove('gone'); }
      };
      $$('.mcard,.mapp', box).forEach(e => { const k = key(e), off = t.gone.has(k); hide(e, off); if (!off && t.y.get(k) !== e._y) moves.push([e, e._y, t.y.get(k)]); });
      $$('.mgroup', box).forEach(e => {
        const off = t.labels ? e.dataset.t !== t.labels : false; hide(e, off);
        const to = t.labels ? 0 : (e.dataset.g === lay.pos[0].i.id ? 0 : lay.pos.find(p => p.i.id === e.dataset.g).y - 22);
        if (!off && to !== e._y) moves.push([e, e._y, to]);
      });
      ps.forEach(p => p.classList.toggle('gone', !!(p._c && p._t) && (t.gone.has(p.dataset.i) || t.gone.has('a:' + p.dataset.a))));
      const svg = $('.threads', box), H = t.H;
      const size = () => { box.style.height = H + 'px'; svg.setAttribute('viewBox', `0 0 ${box.clientWidth || 360} ${H}`); svg.style.height = H + 'px'; };
      cancelAnimationFrame(raf);
      const set = f => { moves.forEach(([e, a, b]) => { e._y = a + (b - a) * f; e.style.top = e._y.toFixed(1) + 'px'; }); ps.forEach(thread); };
      if (!anim || calm() || !moves.length) { set(1); size(); return; }
      // the box grows at once and shrinks at the end, so nothing gliding is ever cut off
      const grow = H > parseFloat(box.style.height || 0); if (grow) size();
      const t0 = performance.now(), D = 380, ease = x => 1 - Math.pow(1 - x, 4);
      const step = now => { const x = Math.min(1, (now - t0) / D); set(ease(x)); if (x < 1) raf = requestAnimationFrame(step); else if (!grow) size(); };
      raf = requestAnimationFrame(step);
      // the zoomed view starts at the top of the map: bring it into view if the page is scrolled past it
      if (zoom) { const r = box.getBoundingClientRect(); if (r.top < 60) scrollBy({ top: r.top - 90, behavior: calm() ? 'auto' : 'smooth' }); }
    }
    document.addEventListener('click', e => {
      if (ui.tab !== 'graph' || e.target.closest('.sheet,.menu,#tabbar,.top')) return;
      const now = performance.now();
      if (e.target.closest('[data-map-back]')) { clearTimeout(pend); tap = null; zoom = false; apply(); return; }
      const c = e.target.closest('[data-map-identity]');
      if (c) {
        // one tap acts at once (pick / unpick); a second tap on the same card within DBL upgrades it to the zoomed view
        const id = c.dataset.mapIdentity, dbl = tap?.id === id && now - tap.t < DBL;
        tap = dbl ? null : { id, t: now }; clearTimeout(pend);
        // zoomed in: a double tap goes back, a single tap opens the card (after DBL, so a double tap can still cancel it)
        if (zoom) { if (dbl) { zoom = false; apply(); } else pend = setTimeout(() => { if (zoom && sel === id) showIdentity(id); }, DBL); return; }
        if (dbl) { sel = id; zoom = true; } else sel = sel === id ? null : id;
        apply(); return;
      }
      // an App tile: in the zoomed view it opens; otherwise the first tap focuses it, a second tap on the focused one opens it
      const m = e.target.closest('[data-map-app]');
      if (m) { const id = m.dataset.mapApp; tap = null; if (zoom || sel === 'a:' + id) showAccount(id); else { sel = 'a:' + id; apply(); } return; }
      // empty space: out of the zoomed view first, then off the picked card
      tap = null; clearTimeout(pend);
      if (zoom) { zoom = false; apply(); } else if (sel) { sel = null; apply(); }
    });
    let rz;
    return {
      // coming back to an unchanged map reuses its DOM and only replays the thread draw-in
      start() {
        running = true; drawn = false; sel = null; zoom = false; tap = null;
        const box = $('#mapBox');
        if (box && built && built === dataVer + ':' + (box.clientWidth || 360)) { apply(false); draw(); } else render();
      },
      stop() { running = false; clearTimeout(pend); },
      // build the map while the browser is idle and the tab is hidden, so the first visit only plays the draw-in
      prebuild() {
        clearTimeout(pre); const idle = window.requestIdleCallback || (f => setTimeout(f, 300));
        pre = setTimeout(() => idle(() => { const box = $('#mapBox'); if (!running && box && built !== dataVer + ':' + (box.clientWidth || 360)) render(); }, { timeout: 2000 }), 400);
      },
      rebuild() { if (running) render(); },
      resize() { if (running) { clearTimeout(rz); rz = setTimeout(render, 120); } },
    };
  })();

  // ---------- end-to-end encrypted sync (Gitee or GitHub private gist) ----------
  const Sync = (() => {
    const CONF = 'atlas.sync', FILE = 'atlas.enc.json', DESC = '账号星图 · 加密数据（只有同步密码能解开）';
    const enc = new TextEncoder(), dec = new TextDecoder();
    // chunked like BackupCrypto: spreading a large buffer into fromCharCode overflows the call stack
    const b64 = buf => { const u = new Uint8Array(buf); let s = ''; for (let k = 0; k < u.length; k += 0x8000) s += String.fromCharCode(...u.subarray(k, k + 0x8000)); return btoa(s); };
    const unb64 = s => Uint8Array.from(atob(String(s).trim()), c => c.charCodeAt(0));
    let conf = (() => { try { return JSON.parse(localStorage.getItem(CONF)); } catch { return null; } })();
    let key = null, timer = null, busy = false, again = false;
    const status = { state: conf ? 'idle' : 'off', at: conf?.at || 0, err: '' };
    const listeners = new Set(); const emit = () => listeners.forEach(f => f());

    async function derive(pass, salt) {
      const base = await crypto.subtle.importKey('raw', enc.encode(pass), 'PBKDF2', false, ['deriveKey']);
      return crypto.subtle.deriveKey({ name: 'PBKDF2', salt, iterations: 310000, hash: 'SHA-256' }, base, { name: 'AES-GCM', length: 256 }, true, ['encrypt', 'decrypt']);
    }
    async function seal(obj) {
      const iv = crypto.getRandomValues(new Uint8Array(12));
      const ct = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, key, enc.encode(JSON.stringify(obj)));
      return JSON.stringify({ v: 1, salt: conf.salt, iv: b64(iv), ct: b64(ct), at: Date.now() });
    }
    async function open(text, k = key) {
      const box = JSON.parse(text);
      const pt = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: unb64(box.iv) }, k, unb64(box.ct));
      return JSON.parse(dec.decode(pt));
    }
    // Two homes for the encrypted file: Gitee (reachable in mainland China without a proxy) or GitHub.
    const HOSTS = {
      gitee: { base: 'https://gitee.com/api/v5', name: 'Gitee' },
      github: { base: 'https://api.github.com', name: 'GitHub' },
    };
    async function gh(path, opt = {}, token = conf?.token, prov = conf?.provider || 'github') {
      const h = HOSTS[prov]; let url = h.base + path, init = { method: opt.method || 'GET', cache: 'no-store', headers: {} };
      if (prov === 'gitee') {
        if (init.method === 'GET') url += (url.includes('?') ? '&' : '?') + 'access_token=' + encodeURIComponent(token);
        else { init.headers['Content-Type'] = 'application/json'; init.body = JSON.stringify({ access_token: token, ...JSON.parse(opt.body || '{}') }); }
      } else {
        init.headers = { Authorization: 'Bearer ' + token, Accept: 'application/vnd.github+json', ...(opt.body ? { 'Content-Type': 'application/json' } : {}) };
        if (opt.body) init.body = opt.body;
      }
      let r;
      try { r = await fetch(url, init); }
      catch { throw new Error(navigator.onLine === false ? '没有网络，联网后会自动同步' : `连不上 ${h.name}` + (prov === 'github' ? '，国内网络建议改用 Gitee' : '')); }
      if (r.status === 401) throw new Error('令牌无效或已过期');
      if (r.status === 403 || r.status === 404) throw new Error(prov === 'gitee' ? '令牌没有 gists 权限' : '令牌没有 gist 权限');
      if (!r.ok) throw new Error(h.name + ' 返回 ' + r.status);
      return r.json();
    }
    async function readGist(id, token, prov) {
      const g = await gh('/gists/' + id, {}, token, prov);
      const f = g.files && g.files[FILE]; if (!f) return null;
      return f.truncated || f.content == null ? (await fetch(f.raw_url)).text() : f.content;
    }
    function merge(a, b) {
      const del = { ...(a.deleted || {}) };
      for (const [id, t] of Object.entries(b.deleted || {})) del[id] = Math.max(del[id] || 0, t);
      const out = { identities: [], accounts: [], deleted: del };
      for (const k of ['identities', 'accounts']) {
        const map = new Map();
        for (const x of [...a[k], ...b[k]]) { const cur = map.get(x.id); if (!cur || (x.updatedAt || 0) > (cur.updatedAt || 0)) map.set(x.id, x); }
        out[k] = [...map.values()].filter(x => !(del[x.id] >= (x.updatedAt || 0)));
      }
      for (const id of Object.keys(del)) if (out.identities.some(x => x.id === id) || out.accounts.some(x => x.id === id)) delete del[id];
      out.identities.sort((x, y) => (x.order ?? 1e9) - (y.order ?? 1e9));
      // drop links to identities that no longer exist
      const ids = new Set(out.identities.map(i => i.id));
      out.accounts.forEach(x => { x.identityIds = x.identityIds.filter(i => ids.has(i)); });
      // forget tombstones older than 90 days
      const old = Date.now() - 90 * DAY; for (const [id, t] of Object.entries(del)) if (t < old) delete del[id];
      // the category list is one value: the side that changed it last wins (a tie takes the larger text, so
      // both sides agree). Categories still used by an account but missing from it are shown at the end.
      const ca = a.categoriesAt || 0, cb = b.categoriesAt || 0;
      const w = ca > cb ? a : cb > ca ? b : (a.categories || []).join('\n') >= (b.categories || []).join('\n') ? a : b;
      if (Array.isArray(w.categories)) out.categories = w.categories;
      if (w.categoriesAt) out.categoriesAt = w.categoriesAt;
      return out;
    }
    const same = (a, b) => JSON.stringify([a.identities, a.accounts, a.categories || null, a.categoriesAt || 0]) === JSON.stringify([b.identities, b.accounts, b.categories || null, b.categoriesAt || 0]);

    async function run() {
      if (!conf || !key || tourOn()) return;   // during the 操作演示 the screen shows sandbox data
      if (busy) { again = true; return; }
      busy = true; status.state = 'syncing'; emit();
      try {
        const text = await readGist(conf.gistId);
        const remote = text ? await open(text) : { identities: [], accounts: [], deleted: {} };
        const merged = merge(state, remote);
        if (!same(merged, state) || JSON.stringify(merged.deleted) !== JSON.stringify(state.deleted || {})) {
          const before = JSON.stringify([state.identities, state.accounts]);
          state = merged; remember(); localStorage.setItem(KEY, JSON.stringify(state));
          if (autoFix24(state)) save();   // an older client may still add an Apple login card
          if (before !== JSON.stringify([state.identities, state.accounts])) { ui.active = Math.min(ui.active, deck().length); render(); refreshSheet(); }
        }
        if (!text || !same(merged, remote) || JSON.stringify(merged.deleted) !== JSON.stringify(remote.deleted || {}))
          await gh('/gists/' + conf.gistId, { method: 'PATCH', body: JSON.stringify({ description: DESC, files: { [FILE]: { content: await seal(merged) } } }) });
        status.state = 'idle'; status.err = ''; status.at = conf.at = Date.now(); localStorage.setItem(CONF, JSON.stringify(conf));
      } catch (e) {
        status.state = 'error'; status.err = navigator.onLine === false ? '没有网络，联网后会自动同步' : (e.message || '同步失败');
      }
      busy = false; emit();
      if (again) { again = false; run(); }
    }

    return {
      get on() { return !!conf; }, status, listeners,
      async init() {
        if (!conf) return;
        try { key = await crypto.subtle.importKey('raw', unb64(conf.key), 'AES-GCM', true, ['encrypt', 'decrypt']); run(); }
        catch { status.state = 'error'; status.err = '本机的同步信息损坏，请重新开启'; emit(); }
        document.addEventListener('visibilitychange', () => { if (!document.hidden) run(); });
        addEventListener('online', run);
      },
      schedule() { if (!conf || !key) return; clearTimeout(timer); timer = setTimeout(run, 1200); },
      now: run,
      get provider() { return conf?.provider || 'github'; },
      async enable(token, pass, prov = 'gitee') {
        token = token.trim();
        const gists = await gh('/gists?per_page=100', {}, token, prov);
        let g = gists.find(x => x.files && x.files[FILE]);
        let remote = null, salt;
        if (g) {
          const text = await readGist(g.id, token, prov); const box = JSON.parse(text);
          salt = box.salt;
          const k = await derive(pass, unb64(salt));
          try { remote = await open(text, k); } catch { throw new Error('同步密码不对（和第一次设置的不一样）'); }
          key = k;
        } else {
          salt = b64(crypto.getRandomValues(new Uint8Array(16)));
          key = await derive(pass, unb64(salt));
        }
        conf = { provider: prov, token, salt, key: b64(await crypto.subtle.exportKey('raw', key)), gistId: g ? g.id : null, at: 0 };
        // sample data stays on this device: only the marked items are taken out (no tombstones) before the first merge
        if (hasDemo()) {
          const d = demoIdSet();
          state.identities = state.identities.filter(i => !d.has(i.id)).map(i => bindIds(i).some(x => d.has(x)) ? setBinds({ ...i }, bindIds(i).filter(x => !d.has(x))) : i);
          state.accounts = state.accounts.filter(a => !d.has(a.id)).map(a => a.identityIds.some(x => d.has(x)) ? { ...a, identityIds: a.identityIds.filter(x => !d.has(x)) } : a);
          remember(); localStorage.setItem(KEY, JSON.stringify(state));
        }
        if (!g) {
          const local = state;
          const made = await gh('/gists', { method: 'POST', body: JSON.stringify({ description: DESC, public: false, files: { [FILE]: { content: await seal(local) } } }) }, token, prov);
          conf.gistId = made.id;
        }
        localStorage.setItem(CONF, JSON.stringify(conf));
        status.state = 'idle'; emit();
        document.addEventListener('visibilitychange', () => { if (!document.hidden) run(); });
        await run(); render();
        return !!g;
      },
      disable() { conf = null; key = null; localStorage.removeItem(CONF); status.state = 'off'; emit(); },
    };
  })();

  const ago = t => { if (!t) return ''; const s = (Date.now() - t) / 1e3; return s < 60 ? '刚刚' : s < 3600 ? Math.floor(s / 60) + ' 分钟前' : s < 86400 ? Math.floor(s / 3600) + ' 小时前' : new Date(t).toLocaleDateString('zh-CN'); };
  function syncLine() {
    const st = Sync.status;
    if (!Sync.on) return '未开启';
    if (st.state === 'syncing') return '正在同步…';
    if (st.state === 'error') return st.err;
    return '已同步 · ' + ago(st.at);
  }
  function syncSheet() {
    const cloud = '<svg viewBox="0 0 24 24"><path d="M7 18a4.5 4.5 0 0 1-.6-8.96A6 6 0 0 1 18 9a4 4 0 0 1-.5 9H7Z"/></svg>';
    if (Sync.on) {
      openSheet(`${closeX}<div class="sheet-body form">
        <div class="form-hero sync-hero" style="--pc:#0a84ff"><img src="icon.png?v=5" class="icon lg" alt=""><b>加密同步已开启</b><p class="sync-state ${Sync.status.state}" id="syncState">${esc(syncLine())}</p></div>
        <div class="group">
          <button class="cell" id="syncNow"><span class="cell-main"><span class="cell-title tint">立即同步</span></span></button>
        </div>
        <p class="hint">数据在这台设备上用你的同步密码加密，再存进你 ${Sync.provider === 'gitee' ? 'Gitee' : 'GitHub'} 账号里的一个私密代码片段。平台和任何人都只能看到乱码。在另一台设备上打开“同步”，选同一个平台，填同一个令牌和同步密码，就会自动合并。</p>
        <div class="group"><button class="cell" id="syncOff"><span class="cell-main"><span class="cell-title destructive-text">在这台设备上关闭同步</span></span></button></div>
        <p class="hint">关闭只影响这台设备，云端的加密数据和本机数据都会保留。</p>
      </div>`, { kind: 'sync' });
      setTimeout(() => {
        $('#syncNow').onclick = () => Sync.now();
        $('#syncOff').onclick = () => { Sync.disable(); closeSheet(); render(); toast('已在这台设备上关闭同步'); };
      }, 0);
      return;
    }
    openSheet(`${bar('取消', '加密同步', '开启', 'id="syncGo"')}<div class="sheet-body form">
      <div class="form-hero sync-hero" style="--pc:#0a84ff"><span class="icon lg sync-ic">${cloud}</span><b>在你的所有设备上同步</b><p class="sync-sub">端到端加密，只有你的同步密码能解开</p></div>
      <div class="sec-title">存放在哪里</div>
      <div class="seg prov-seg" id="provSeg"><button class="on" data-p="gitee">Gitee · 国内直连</button><button data-p="github">GitHub</button></div>
      <div class="sec-title" id="tokTitle">Gitee 私人令牌</div>
      <div class="group"><div class="field" id="tokField"><input id="sTok" type="password" placeholder="32 位私人令牌" autocomplete="off" autocapitalize="off" autocorrect="off" spellcheck="false"></div></div>
      <p class="hint" id="tokHint"></p>
      <div class="sec-title">同步密码</div>
      <div class="group"><div class="field" id="pwField"><input id="sPw" type="password" placeholder="至少 8 位，所有设备填同一个" autocomplete="new-password"></div></div>
      <p class="hint">同步密码不会上传，也没法找回。忘了它，云端数据就打不开了，本机数据不受影响。</p>
      <p class="hint">iPhone / 安卓 App 还能用 WebDAV（如坚果云）同步；网页版受浏览器跨域限制，只支持 Gist。</p>
    </div>`, { kind: 'form' });
    const PROV = {
      gitee: { title: 'Gitee 私人令牌', ph: '32 位私人令牌', ok: t => /^[0-9a-f]{32}$/i.test(t),
        hint: '只需要勾选 gists 权限。<a href="https://gitee.com/profile/personal_access_tokens/new" target="_blank" rel="noopener">在 Gitee 创建一个</a>，国内网络不用代理也能同步。' },
      github: { title: 'GitHub 令牌', ph: 'ghp_… 或 github_pat_…', ok: t => /^(ghp_|github_pat_|gho_)\w{20,}/.test(t),
        hint: '只需要 gist 权限。<a href="https://github.com/settings/tokens/new?scopes=gist&description=%E8%B4%A6%E5%8F%B7%E6%98%9F%E5%9B%BE%E5%90%8C%E6%AD%A5" target="_blank" rel="noopener">在 GitHub 创建一个</a>，有效期选“无期限”最省心。国内网络可能需要代理。' },
    };
    let prov = 'gitee';
    const paintProv = () => {
      const P = PROV[prov];
      $$('#provSeg button').forEach(b => b.classList.toggle('on', b.dataset.p === prov));
      $('#tokTitle').textContent = P.title; $('#sTok').placeholder = P.ph; $('#tokHint').innerHTML = P.hint;
    };
    setTimeout(() => {
      paintProv();
      $$('#provSeg button').forEach(b => b.onclick = () => { prov = b.dataset.p; paintProv(); });
      $('#syncGo').onclick = async () => {
        const tok = $('#sTok').value, pw = $('#sPw').value;
        const shake = id => { const f = $(id); f.classList.remove('invalid'); void f.offsetWidth; f.classList.add('invalid'); };
        if (!PROV[prov].ok(tok.trim())) { shake('#tokField'); toast('令牌格式不对'); return; }
        if (pw.length < 8) { shake('#pwField'); toast('同步密码至少 8 位'); return; }
        const btn = $('#syncGo'); btn.disabled = true; btn.textContent = '连接中…';
        try { const found = await Sync.enable(tok, pw, prov); closeSheet(); toast(found ? '已连接，数据已合并' : '同步已开启'); }
        catch (e) { btn.disabled = false; btn.textContent = '开启'; toast(e.message || '连接失败'); }
      };
    }, 0);
  }
  Sync.listeners.add(() => {
    const el = $('#syncState'); if (el) { el.textContent = syncLine(); el.className = 'sync-state ' + Sync.status.state; }
    const m = $('#menu [data-act="sync"] small'); if (m) m.textContent = syncLine();
    const f = $('#footnote'); if (f) f.textContent = Sync.on ? '已开启端到端加密同步。不记录任何密码。' : '数据只保存在这台设备的浏览器里，不记录任何密码。想在多台设备上用，可以开启加密同步。';
  });

  // ---------- 2.5 操作演示: a hands-on tour on the real screens ----------
  // A spotlight sits on the control to use and says what to tap; the step moves on when the user does it.
  // It runs on sandbox data (one 示例邮箱): save() and sync skip it, and the real data is back when it ends.
  let realState = null;
  function tourOn() { return realState !== null; }
  const Tour = (() => {
    const STEPS = [
      { sel: '#addBtn', t: '点右上角的 +', b: '先添加一个 App 试试。这是演示，不会保存。', done: () => !!$('#pkGrid') },
      { sel: '#pkGrid .pk[data-pk]', t: '点一个 App 选上它', b: '也可以在上面搜索，搜不到的会从 App Store 找。', done: () => $('#pkNext') && !$('#pkNext').disabled },
      { sel: '#pkNext', t: '点「下一步」', b: '接下来选它怎么登录。', done: () => !!$('#pkSave') },
      { sel: '#idPicks .check-cell[data-id]', t: '点「示例邮箱」', b: '选这个 App 用哪个邮箱、手机号、微信或 QQ 登录，可以多选。', done: () => !!$('#idPicks .check-cell.on') },
      { sel: '#pkSave', t: '点「添加」保存', b: '就记下来了。', done: () => state.accounts.length > 0 },
      { sel: null, t: '它已经连到关系图上了', b: '以后换手机号、注销邮箱前，来这里看一眼牵连了哪些 App。演示数据会在结束时清掉。' },
    ];
    let k = 0, timer = 0, first = false, layer = null;
    function paint() {
      const st = STEPS[k], el = st.sel && $(st.sel), hole = $('.tour-hole', layer), tip = $('.tour-tip', layer);
      const r = el && el.getBoundingClientRect(), ok = r && r.width > 0;
      layer.classList.toggle('dim', !ok);
      if (ok) Object.assign(hole.style, { display: '', left: r.left - 8 + 'px', top: r.top - 8 + 'px', width: r.width + 16 + 'px', height: r.height + 16 + 'px' });
      else hole.style.display = 'none';
      tip.classList.toggle('top', !ok || r.top + r.height / 2 > innerHeight / 2);
      const key = k + ':' + first;
      if (tip.dataset.k === key) return; tip.dataset.k = key;
      const last = k === STEPS.length - 1, offer = last && first && !hasReal(realState) && !Sync.on;
      tip.innerHTML = `<div class="tour-h"><b>${esc(st.t)}</b><small>${k + 1} / ${STEPS.length}</small></div><p>${esc(st.b)}</p>
        <div class="tour-a">${last ? `${offer ? '<button data-tour="demo">载入示例看看</button>' : ''}<button class="tour-go" data-tour="done">完成</button>` : '<button data-tour="skip">跳过演示</button>'}</div>`;
      if (!calm()) tip.animate([{ opacity: 0, transform: 'translateY(6px)' }, { opacity: 1, transform: 'none' }], { duration: 260, easing: 'cubic-bezier(.32,.72,0,1)' });
    }
    function tick() {
      if (!tourOn()) return;
      while (k < 5 && STEPS[k].done()) {
        k++;
        if (k === 5) { closeSheet(); setTab('graph'); }
      }
      const inPicker = $('#pkGrid'), inWho = $('#pkSave');
      // the picker was closed or stepped back half way: follow the user, never get stuck
      if (k > 0 && k < 5 && !inPicker && !inWho) k = 0;
      if (k >= 3 && k < 5 && inPicker) k = 1;
      if (k === 2 && $('#pkNext')?.disabled) k = 1;
      if (k === 4 && !$('#idPicks .check-cell.on')) k = 3;
      paint();
    }
    function start(firstRun) {
      if (tourOn()) return;
      first = !!firstRun;
      closeSheet(); $('#menu').classList.remove('open'); closeSpot();
      realState = state;
      state = { identities: [{ id: uid(), type: 'email', value: 'me@example.com', label: '示例邮箱', color: COLORS[0], notes: '', demo: true }], accounts: [], deleted: {}, ...(realState.categories ? { categories: realState.categories } : {}) };
      remember(); setTab('home'); setKind('email'); render();
      layer = document.createElement('div'); layer.id = 'tourLayer';
      layer.innerHTML = '<div class="tour-hole"></div><div class="tour-tip"></div>';
      document.body.appendChild(layer);
      layer.addEventListener('click', e => { const b = e.target.closest('[data-tour]'); if (b) finish(b.dataset.tour === 'demo'); });
      k = 0; tick(); timer = setInterval(tick, 150);
    }
    function finish(demoAfter = false) {
      if (!tourOn()) return;
      clearInterval(timer); layer?.remove(); layer = null;
      closeSheet();
      state = realState; realState = null; remember();
      localStorage.setItem('atlas.tourDone', '1');
      setTab('home'); setKind(ui.kind); render(); Sync.schedule();
      if (demoAfter) loadDemo();
    }
    return { start, finish };
  })();

  // ---------- 2.5 分享我的星图: a card image, values hidden by default ----------
  const FONT = '-apple-system, BlinkMacSystemFont, "PingFang SC", "Hiragino Sans GB", "Noto Sans SC", "Microsoft YaHei", sans-serif';
  const loadImg = src => new Promise(ok => { if (!src) return ok(null); const im = new Image(); im.onload = () => ok(im); im.onerror = () => ok(null); im.src = src; });
  function rr(g, x, y, w, h, r) { g.beginPath(); g.moveTo(x + r, y); g.arcTo(x + w, y, x + w, y + h, r); g.arcTo(x + w, y + h, x, y + h, r); g.arcTo(x, y + h, x, y, r); g.arcTo(x, y, x + w, y, r); g.closePath(); }
  function fitText(g, t, max) { if (g.measureText(t).width <= max) return t; let s = [...t]; while (s.length && g.measureText(s.join('') + '…').width > max) s.pop(); return s.join('') + '…'; }
  function skinStops(c) { const m = SKINS[c] ? [...SKINS[c][1].matchAll(/(#[0-9a-f]{6}) (\d+)%/gi)].map(x => [x[1], +x[2] / 100]) : []; return m.length ? m : [[c, 0], [c, 1]]; }
  async function drawShare(ids, hide) {
    const light = document.documentElement.dataset.theme === 'light', W = 360, S = 3;
    const fg = light ? '#1c1c1e' : '#ffffff', sub = light ? 'rgba(60,60,67,.7)' : 'rgba(255,255,255,.62)';
    const accs = state.accounts.filter(a => a.identityIds.some(x => ids.some(i => i.id === x)));
    const order = catList(), cats = Object.entries(accs.reduce((m, a) => (m[a.category] = (m[a.category] || 0) + 1, m), {})).sort((a, b) => b[1] - a[1] || order.indexOf(a[0]) - order.indexOf(b[0]));
    const lists = ids.map(i => accountsOf(i.id)), rows = l => Math.max(1, Math.ceil(Math.min(l.length, 14) / 7));
    const H = 22 + 44 + 14 + 58 + 14 + (cats.length ? 26 : 0) + lists.reduce((h, l) => h + 14 + 22 + rows(l) * 42 + 10 + 12, 0) + 30 + 22;
    const c = document.createElement('canvas'); c.width = W * S; c.height = H * S;
    const g = c.getContext('2d'); g.scale(S, S);
    const bg = g.createLinearGradient(0, 0, 0, H); bg.addColorStop(0, light ? '#ffffff' : '#15151b'); bg.addColorStop(1, light ? '#eef0f6' : '#07070a');
    rr(g, 0, 0, W, H, 28); g.fillStyle = bg; g.fill(); g.save(); rr(g, 0, 0, W, H, 28); g.clip();
    const tints = await Promise.all(ids.map(tintHex));
    const acc = tints[0] || '#0a84ff', gl = g.createRadialGradient(54, 0, 0, 54, 0, 330);
    gl.addColorStop(0, acc + (light ? '40' : '73')); gl.addColorStop(1, acc + '00'); g.fillStyle = gl; g.fillRect(0, 0, W, H);
    const logo = await loadImg('icon.png?v=5');
    let y = 22;
    if (logo) { g.save(); rr(g, 22, y, 40, 40, 10); g.clip(); g.drawImage(logo, 22, y, 40, 40); g.restore(); }
    g.fillStyle = fg; g.font = `700 22px ${FONT}`; g.textBaseline = 'alphabetic'; g.fillText('我的账号星图', 74, y + 22);
    const d = new Date(); g.fillStyle = sub; g.font = `400 12px ${FONT}`; g.fillText(`${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`, 74, y + 39);
    y += 44 + 14;
    [[ids.length, '个身份'], [accs.length, '个 App'], [cats.length, '个分类']].forEach(([n, l], k) => {
      const w = (W - 44 - 16) / 3, x = 22 + k * (w + 8);
      rr(g, x, y, w, 58, 16); g.fillStyle = light ? 'rgba(0,0,0,.05)' : 'rgba(255,255,255,.07)'; g.fill();
      g.textAlign = 'center'; g.fillStyle = fg; g.font = `700 22px ${FONT}`; g.fillText(String(n), x + w / 2, y + 30);
      g.fillStyle = sub; g.font = `400 11px ${FONT}`; g.fillText(l, x + w / 2, y + 47); g.textAlign = 'left';
    });
    y += 58 + 14;
    if (cats.length) { g.fillStyle = sub; g.font = `500 12px ${FONT}`; g.fillText(fitText(g, cats.map(([k, n]) => `${k} ${n}`).join('  ·  '), W - 44), 22, y + 12); y += 26; }
    for (const [n, i] of ids.entries()) {
      const list = lists[n], h = 14 + 22 + rows(list) * 42 + 10;
      const lg = g.createLinearGradient(22 + (W - 44) * .21, y, 22 + (W - 44) * .79, y + h);
      for (const [col, at] of skinStops(tints[n])) lg.addColorStop(at, col);
      rr(g, 22, y, W - 44, h, 20); g.fillStyle = lg; g.fill(); g.strokeStyle = 'rgba(255,255,255,.22)'; g.lineWidth = .6; g.stroke();
      const head = typeName(i) + (hide ? (i.label && !ui.hideNames ? ' · ' + i.label : '') : ' ' + maskValue(i));
      g.fillStyle = '#fff'; g.font = `600 13px ${FONT}`; const cnt = `→ ${list.length} 个 App`, cw = g.measureText(cnt).width;
      g.fillText(cnt, W - 36 - cw, y + 27);
      g.font = `600 15px ${FONT}`; g.fillText(fitText(g, head, W - 72 - cw - 10), 36, y + 28);
      const shown = list.slice(0, 14), more = list.length > 14;
      for (const [j, a] of shown.entries()) {
        const x = 36 + (j % 7) * 42, iy = y + 14 + 22 + 6 + Math.floor(j / 7) * 42;
        g.save(); rr(g, x, iy, 34, 34, 8); g.clip();
        if (more && j === 13) { g.fillStyle = 'rgba(255,255,255,.25)'; g.fillRect(x, iy, 34, 34); g.fillStyle = '#fff'; g.font = `700 12px ${FONT}`; g.textAlign = 'center'; g.fillText('+' + (list.length - 13), x + 17, iy + 21); g.textAlign = 'left'; }
        else {
          // only same-origin / data: images, so the canvas can still be exported
          const im = await loadImg(customIcon(a) || localIcon(a));
          if (im) g.drawImage(im, x, iy, 34, 34);
          else { g.fillStyle = brand(a); g.fillRect(x, iy, 34, 34); g.fillStyle = '#fff'; g.font = `600 15px ${FONT}`; g.textAlign = 'center'; g.fillText([...(a.name || '?').trim()][0]?.toUpperCase() || '?', x + 17, iy + 22); g.textAlign = 'left'; }
        }
        g.restore();
      }
      y += h + 12;
    }
    y += 8; g.fillStyle = fg; g.font = `600 13px ${FONT}`; g.fillText('账号星图', 22, y + 12);
    g.fillStyle = sub; g.font = `400 12px ${FONT}`; const u = 'huichen.dev/account-atlas'; g.fillText(u, W - 22 - g.measureText(u).width, y + 12);
    g.restore();
    return c;
  }
  function shareSheet() {
    const withApps = state.identities.filter(i => state.accounts.some(a => a.identityIds.includes(i.id)));
    if (!withApps.length) return toast('还没有关联了 App 的身份');
    let hide = true; const chosen = new Set(withApps.map(i => i.id)); let seq = 0, canvas = null;
    openSheet(`${bar('取消', '分享我的星图', '分享', 'id="shareGo"')}<div class="sheet-body form">
      <div class="share-prev"><img id="sharePrev" alt="星图卡片预览"></div>
      <div class="group" style="margin-top:16px"><label class="field switch-row"><span>隐藏所有账号</span><input type="checkbox" class="switch" id="shHide" checked></label></div>
      <p class="hint">打开时卡片上只有身份的种类和数量，不出现任何邮箱、手机号、QQ 号或微信号。</p>
      <div class="sec-title">包含哪些身份</div>
      <div class="group" id="shIds">${withApps.map(i => `<button class="check-cell on" data-sh="${i.id}" style="--c:${ic(i)}"><i></i><span class="cell-main"><span class="cell-title">${esc(ttl(i))}</span><span class="cell-sub">${esc(typeName(i))} · ${accountsOf(i.id).length} 个 App</span></span>${ICON.tick}</button>`).join('')}</div>
    </div>`, { kind: 'share' });
    const redraw = async () => {
      const n = ++seq, c = await drawShare(withApps.filter(i => chosen.has(i.id)), hide);
      if (n !== seq || !$('#sharePrev')) return; canvas = c; $('#sharePrev').src = c.toDataURL('image/png');
    };
    setTimeout(() => {
      redraw();
      $('#shHide').onchange = e => { hide = e.target.checked; redraw(); };
      $('#shIds').onclick = e => { const b = e.target.closest('[data-sh]'); if (!b) return; const id = b.dataset.sh; chosen.has(id) ? chosen.delete(id) : chosen.add(id); b.classList.toggle('on', chosen.has(id)); redraw(); };
      $('#shareGo').onclick = () => {
        if (!canvas || !chosen.size) return toast('选几个身份放进卡片里');
        canvas.toBlob(async blob => {
          if (!blob) return toast('图片没生成成功');
          const name = `账号星图-${new Date().toISOString().slice(0, 10)}.png`, file = new File([blob], name, { type: 'image/png' });
          try { if (navigator.canShare?.({ files: [file] })) { await navigator.share({ files: [file], title: '我的账号星图' }); return; } } catch (err) { if (err?.name === 'AbortError') return; }
          const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1500); toast('图片已保存');
        }, 'image/png');
      };
    }, 0);
  }

  // ---------- 星图年报 (docs/year-report.md): mirrors YearReportModel.kt / YearReport.swift ----------
  const YR_KW = { '社交': ['社交恒星', '朋友在哪，你的账号就亮在哪'], '购物': ['剁手星云', '购物车是你的第二故乡'], '支付金融': ['理财星座', '每一笔都记得清清楚楚'],
    '开发': ['代码行星', 'commit 之外，账号也井井有条'], 'AI': ['AI 探路者', '新模型一出，你总是第一批'], '娱乐': ['追剧星球', '片单比账号还长'],
    '游戏': ['游戏宇宙', '每个区服都有你的名字'], '出行': ['漫游彗星', '车票机票酒店，一路都在'], '生活': ['生活家', '吃喝玩乐，一个不落'],
    '工具': ['效率卫星', '好用的工具，你都收着'], '加密': ['链上旅人', '钱包和交易所都有你的足迹'] };
  const yrDefaultYear = (d = new Date()) => d.getMonth() === 0 ? d.getFullYear() - 1 : d.getFullYear();
  const yrDay = t => { const d = new Date(t); return new Date(d.getFullYear(), d.getMonth(), d.getDate()); };
  const yrKey = d => `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`;
  function yrKeyword(cats, added) {
    const many = ['多面星图', '哪一类都有一点，哪一类都不偏'];
    if (!added) return ['安静的一年', '星图没怎么变，也是一种从容'];
    const top = cats[0]; if (!top) return many;
    if (cats.length >= 3 && top[1] === cats[1][1]) return many;
    if (top[0] === '其他') return many;
    return YR_KW[top[0]] || [`${top[0]}星人`, `这一年，「${top[0]}」最常出现在你的星图里`];
  }
  function yearReport(d, year, today = new Date()) {
    const accs = d.accounts.filter(a => !isDemo(a)), ids = d.identities.filter(i => !isDemo(i));
    const inYear = accs.filter(a => new Date(a.createdAt || 0).getFullYear() === year).sort((a, b) => a.createdAt - b.createdAt);
    const end = today.getFullYear() > year ? new Date(year, 11, 31) : yrDay(today);
    const firstEver = accs.reduce((m, a) => !m || a.createdAt < m.createdAt ? a : m, null);
    const together = firstEver ? Math.max(0, Math.round((end - yrDay(firstEver.createdAt)) / DAY)) : 0;
    const known = new Set(ids.map(i => i.id));
    const ranked = ids.map((i, k) => ({ id: i.id, k, yearCount: inYear.filter(a => a.identityIds.includes(i.id)).length, total: accs.filter(a => a.identityIds.includes(i.id)).length }))
      .filter(x => x.total > 0).sort((a, b) => b.yearCount - a.yearCount || b.total - a.total || a.k - b.k);
    const used = new Set(inYear.flatMap(a => a.identityIds).filter(x => known.has(x))).size;
    const months = Array(12).fill(0); inYear.forEach(a => months[new Date(a.createdAt).getMonth()]++);
    const mx = Math.max(...months), busiestMonth = mx > 0 ? months.indexOf(mx) + 1 : null;
    const byDay = new Map(); inYear.forEach(a => { const k = yrKey(yrDay(a.createdAt)); if (!byDay.has(k)) byDay.set(k, { date: yrDay(a.createdAt), list: [] }); byDay.get(k).list.push(a); });
    const days = [...byDay.values()].sort((a, b) => a.date - b.date);
    const bd = [...days].sort((a, b) => b.list.length - a.list.length || a.date - b.date)[0];
    let streak = 0, run = 0, prev = null;
    for (const x of days) { run = prev && yrKey(new Date(prev.getFullYear(), prev.getMonth(), prev.getDate() + 1)) === yrKey(x.date) ? run + 1 : 1; streak = Math.max(streak, run); prev = x.date; }
    const lateKey = a => { const t = new Date(a.createdAt); return ((t.getHours() + 2) % 24) * 60 + t.getMinutes(); };
    const late = inYear.filter(a => { const h = new Date(a.createdAt).getHours(); return h >= 22 || h < 5; }).reduce((m, a) => !m || lateKey(a) > lateKey(m) ? a : m, null);
    const order = catList(d);
    const cats = Object.entries(inYear.reduce((m, a) => (m[a.category] = (m[a.category] || 0) + 1, m), {}))
      .sort((a, b) => b[1] - a[1] || (order.indexOf(a[0]) + 1 || 1e9) - (order.indexOf(b[0]) + 1 || 1e9));
    const [keyword, keywordLine] = yrKeyword(cats, inYear.length);
    const heavyC = ranked.reduce((m, x) => !m || x.total > m.total ? x : m, null), heavy = heavyC && heavyC.total >= 8 ? heavyC : null;
    return { year, added: inYear.length, total: accs.length, identitiesUsed: used, firstEver, daysTogether: together, firstOfYear: inYear[0] || null,
      lastOfYear: inYear[inYear.length - 1] || null, topIdentities: ranked.slice(0, 5), months, busiestMonth,
      busiestDay: bd ? { date: bd.date, count: bd.list.length, names: bd.list.slice(0, 3).map(a => a.name) } : null, streak, lateNight: late, cats, keyword, keywordLine, heavy, inYear };
  }
  const yrYmd = t => { const d = new Date(t); return `${d.getFullYear()}.${d.getMonth() + 1}.${d.getDate()}`; };
  const yrMd = t => { const d = new Date(t); return `${d.getMonth() + 1} 月 ${d.getDate()} 日`; };
  const yrHm = t => { const d = new Date(t); return `${d.getHours()}:${String(d.getMinutes()).padStart(2, '0')}`; };
  function yrPages(r) {
    const P = [], K = s => `<div class="yr-k">${esc(s)}</div>`, H = s => `<h2 class="yr-h">${esc(s).replace(/\n/g, '<br>')}</h2>`, B = s => `<p class="yr-b">${esc(s)}</p>`;
    const big = (n, u) => `<div class="yr-big"><span class="yr-st" data-t="${esc(n)}">${esc(n)}</span><b>${esc(u)}</b></div>`;
    const mini = i => idIcon(i);
    P.push(['#07071c', '#2d1260', `<div class="yr-sp"></div><div class="yr-cover">回顾我的</div><div class="yr-st yr-rot" data-t="${r.year}">${r.year}</div><div class="yr-cover">账号星图</div>${B('这一年你在哪些地方留下了账号，用了哪些身份，都在这几页里。只用这个浏览器里的数据，不上传。')}<div class="yr-sp2"></div>`]);
    if (!r.total) { P.push(['#0b1a3a', '#1f1b78', `<div class="yr-sp"></div>${H('星图还空着')}${B('添加第一个邮箱或手机号，再记下它注册过的 App，明年这里就有你的故事了。')}<div class="yr-sp2"></div>`]); return P; }
    P.push(['#0a3cff', '#3b1fb8', K('这一年') + H('你在星图里\n新点亮了') + big(r.added, '个网站与 App') +
      B(r.added ? `它们挂在 ${r.identitiesUsed} 个身份下面。到现在，你的星图一共有 ${r.total} 颗星。` : `今年没有新账号，星图稳稳当当。现在一共记着 ${r.total} 个。`)]);
    if (r.firstEver) {
      const it = [[yrYmd(r.firstEver.createdAt), `你记下了第一个账号「${r.firstEver.name}」`, `至今已经 ${r.daysTogether} 天`]];
      if (r.firstOfYear && r.firstOfYear.id !== r.firstEver.id) it.push([yrYmd(r.firstOfYear.createdAt), `${r.year} 年的第一颗星：「${r.firstOfYear.name}」`]);
      if (r.lastOfYear && r.lastOfYear.id !== r.firstOfYear?.id && r.lastOfYear.id !== r.firstEver.id) it.push([yrYmd(r.lastOfYear.createdAt), `最近一次，你添加了「${r.lastOfYear.name}」`]);
      P.push(['#1a1060', '#b0306a', H('你和星图的\n时间线') + `<div class="yr-tl">${it.map(([d, t, s]) => `<div class="yr-ti"><i></i><div><b>${esc(d)}</b><span>${esc(t)}</span>${s ? `<small>${esc(s)}</small>` : ''}</div></div>`).join('')}</div>`]);
    }
    const tops = r.topIdentities.map(x => [x, idById(x.id)]).filter(x => x[1]);
    if (tops.length) {
      const [x, i] = tops[0];
      P.push(['#1c0a2e', '#a8401c', K('年度主力身份') + H(r.added ? '这一年\n最常出场的是它' : '撑起星图的\n是它') +
        `<div class="yr-top">${mini(i)}<div><div><em>#1</em><u>${esc(typeName(i))}</u></div><b>${esc(ttl(i))}</b><small>${x.yearCount ? `今年 +${x.yearCount} · 一共 ${x.total} 个 App` : `一共 ${x.total} 个 App`}</small></div></div>` +
        tops.slice(1).map(([y, j], k) => `<div class="yr-rk"><em>#${k + 2}</em>${mini(j)}<span>${esc(ttl(j))}</span><b>${y.yearCount ? '+' + y.yearCount : y.total}</b></div>`).join('')]);
    }
    if (r.added) {
      const mx = Math.max(1, ...r.months), d = r.busiestDay;
      P.push(['#002b3d', '#008f88', K('最忙的时候') + H(`${r.busiestMonth} 月\n你最勤快`) +
        `<div class="yr-bars">${r.months.map((v, k) => `<div class="${k + 1 === r.busiestMonth ? 'hi' : ''}">${v && k + 1 === r.busiestMonth ? `<small>${v}</small>` : ''}<i style="--h:${6 + 130 * v / mx}px;--d:${k * 40}ms;opacity:${v ? 1 : .4}"></i><span>${k + 1}</span></div>`).join('')}</div>` +
        (d && d.count >= 2 ? B(`${yrMd(d.date)}那天，你一口气加了 ${d.count} 个：${d.names.join('、')}${d.count > d.names.length ? ' 等' : ''}`) : '')]);
    }
    if (r.streak >= 2 || r.lateNight) {
      let h = K('一些小事');
      if (r.lateNight) h += H(`最晚的一次\n是 ${yrHm(r.lateNight.createdAt)}`) + B(`${yrMd(r.lateNight.createdAt)}深夜，你还在记「${r.lateNight.name}」。早点睡呀。`) + '<div style="height:34px"></div>';
      if (r.streak >= 2) h += big(r.streak, '天连续添加') + B('这是你今年最长的一段连续记录。');
      P.push(['#05051a', '#232070', h]);
    }
    if (r.added) P.push(['#ff7a00', '#e0245e', K('年度关键词') + `<div class="yr-kw">${esc(r.keyword)}</div>` + B(r.keywordLine) +
      `<div class="yr-cats">${r.cats.slice(0, 5).map(([n, c]) => { const f = c / r.added; return `<div><p><span>${esc(n)}</span><small>${c} 个 · ${Math.floor(f * 100)}%</small></p><i><b style="width:${Math.max(3, f * 100)}%"></b></i></div>`; }).join('')}</div>`]);
    const hv = r.heavy && idById(r.heavy.id);
    if (hv) P.push(['#062a20', '#138a4a', K('星图体检') + H(`${r.heavy.total} 个 App\n都靠这一个${typeName(hv)}`) +
      B(`「${ttl(hv)}」是你的顶梁柱。记得给它开两步验证，换手机号或者忘记密码时，这一串都会受影响。`)]);
    P.push(['#0c0c14', '#2a1a4a', K(`我的 ${r.year}`) + `<div class="yr-sum"><img id="yrImg" alt="星图年报"></div>`, true]);
    return P;
  }
  async function drawYearCard(r) {
    const W = 320, S = 3, top = r.topIdentities.map(x => idById(x.id)).find(Boolean);
    const recent = [...r.inYear].sort((a, b) => b.createdAt - a.createdAt).slice(0, 7);
    const lines = [top && `主力身份 · ${typeName(top)} ${ttl(top)}`, r.busiestMonth && `最勤快的月份 · ${r.busiestMonth} 月`, r.cats[0] && `最常记的分类 · ${r.cats[0][0]}`].filter(Boolean);
    const H = 22 + 30 + 18 + 16 + 42 + 16 + 64 + 14 + lines.length * 20 + (recent.length ? 14 + 32 : 0) + 16 + 14 + 22;
    const c = document.createElement('canvas'); c.width = W * S; c.height = H * S;
    const g = c.getContext('2d'); g.scale(S, S);
    const bg = g.createLinearGradient(0, 0, 0, H); bg.addColorStop(0, '#2a1260'); bg.addColorStop(.55, '#c0306a'); bg.addColorStop(1, '#ff8a00');
    rr(g, 0, 0, W, H, 28); g.fillStyle = bg; g.fill(); g.save(); rr(g, 0, 0, W, H, 28); g.clip();
    let s = r.year; const rnd = () => (s = (s * 9301 + 49297) % 233280) / 233280;
    for (let k = 0; k < 40; k++) { g.fillStyle = `rgba(255,255,255,${.25 + rnd() * .5})`; g.beginPath(); g.arc(rnd() * W, rnd() * H * .6, .6 + rnd() * 1.6, 0, 7); g.fill(); }
    const logo = await loadImg('icon.png?v=5');
    let y = 22;
    if (logo) { g.save(); rr(g, 22, y, 30, 30, 8); g.clip(); g.drawImage(logo, 22, y, 30, 30); g.restore(); }
    g.textBaseline = 'alphabetic'; g.fillStyle = '#fff'; g.font = `700 16px ${FONT}`; g.fillText('星图年报', 60, y + 21);
    g.fillStyle = '#ffd60a'; g.font = `900 16px ${FONT}`; const yt = String(r.year); g.fillText(yt, W - 22 - g.measureText(yt).width, y + 21);
    y += 30 + 18; g.fillStyle = 'rgba(255,255,255,.75)'; g.font = `600 12px ${FONT}`; g.fillText('年度关键词', 22, y + 12);
    y += 16; g.fillStyle = '#fff'; g.font = `900 34px ${FONT}`; g.fillText(fitText(g, r.keyword, W - 44), 22, y + 34);
    y += 42 + 16;
    [[r.added, '今年新增'], [r.total, '星图总数'], [r.daysTogether, '相伴天数']].forEach(([n, l], k) => {
      const w = (W - 44 - 16) / 3, x = 22 + k * (w + 8);
      rr(g, x, y, w, 64, 14); g.fillStyle = 'rgba(0,0,0,.22)'; g.fill();
      g.textAlign = 'center'; g.fillStyle = '#fff'; g.font = `900 22px ${FONT}`; g.fillText(String(n), x + w / 2, y + 34);
      g.fillStyle = 'rgba(255,255,255,.75)'; g.font = `500 11px ${FONT}`; g.fillText(l, x + w / 2, y + 52); g.textAlign = 'left';
    });
    y += 64 + 14;
    for (const t of lines) { g.fillStyle = '#fff'; g.font = `600 13px ${FONT}`; g.fillText(fitText(g, t, W - 44), 22, y + 14); y += 20; }
    if (recent.length) {
      y += 14;
      for (const [j, a] of recent.entries()) {
        const x = 22 + j * 38; g.save(); rr(g, x, y, 32, 32, 7.5); g.clip();
        const im = await loadImg(customIcon(a) || localIcon(a));
        if (im) g.drawImage(im, x, y, 32, 32);
        else { g.fillStyle = brand(a); g.fillRect(x, y, 32, 32); g.fillStyle = '#fff'; g.font = `600 14px ${FONT}`; g.textAlign = 'center'; g.fillText([...(a.name || '?').trim()][0]?.toUpperCase() || '?', x + 16, y + 21); g.textAlign = 'left'; }
        g.restore();
      }
      y += 32;
    }
    y += 16; g.fillStyle = 'rgba(255,255,255,.7)'; g.font = `500 11px ${FONT}`; g.fillText('账号星图 · huichen.dev/account-atlas', 22, y + 11);
    g.restore();
    return c;
  }
  function openYearReport(year = yrDefaultYear()) {
    $('#menu')?.classList.remove('open');
    const r = yearReport(state, year), pages = yrPages(r);
    let at = 0, canvas = null;
    document.getElementById('yr')?.remove();
    const el = document.createElement('div'); el.id = 'yr'; el.setAttribute('role', 'dialog'); el.setAttribute('aria-label', `${year} 星图年报`);
    document.body.appendChild(el);
    const stars = seed => { let s = seed; const rnd = () => (s = (s * 9301 + 49297) % 233280) / 233280;
      return Array.from({ length: 60 }, () => `<i style="left:${rnd() * 100}%;top:${rnd() * 100}%;--s:${.5 + rnd() * 1.6}px;--d:${-rnd() * 6}s"></i>`).join(''); };
    const show = () => {
      const [a, b, html, last] = pages[at];
      el.innerHTML = `<div class="yr-bg" style="--a:${a};--b:${b}"><div class="yr-stars">${stars(at * 31 + year)}</div></div>
        <div class="yr-top-bar"><div class="yr-prog">${pages.map((_, k) => `<i class="${k <= at ? 'on' : ''}"></i>`).join('')}</div>
        <div class="yr-head"><img src="icon.png?v=5" alt=""><b>星图年报</b><em>${year}</em><button class="yr-x" aria-label="关闭">✕</button></div></div>
        <div class="yr-page">${html}</div>
        <div class="yr-foot"><span>${at + 1} / ${pages.length}</span>${last ? '<button class="yr-go yr-share">分享年报</button>' : `<button class="yr-go">${at ? '下一页' : '开始'} →</button>`}</div>`;
      $$('.yr-page > *', el).forEach((n, k) => n.style.setProperty('--i', k));
      if (last) drawYearCard(r).then(c => { canvas = c; const im = $('#yrImg', el); if (im) im.src = c.toDataURL('image/png'); });
    };
    const go = d => { const n = Math.max(0, Math.min(pages.length - 1, at + d)); if (n !== at) { at = n; show(); } };
    const close = () => { el.remove(); document.removeEventListener('keydown', key); };
    const key = e => { if (e.key === 'Escape') close(); if (e.key === 'ArrowRight' || e.key === ' ') go(1); if (e.key === 'ArrowLeft') go(-1); };
    document.addEventListener('keydown', key);
    let sx = null;
    el.addEventListener('pointerdown', e => { sx = e.clientX; });
    el.addEventListener('click', e => {
      if (e.target.closest('.yr-x')) return close();
      if (e.target.closest('.yr-share')) {
        if (!canvas) return;
        return canvas.toBlob(async blob => {
          if (!blob) return toast('图片没生成成功');
          const name = `星图年报-${year}.png`, file = new File([blob], name, { type: 'image/png' });
          try { if (navigator.canShare?.({ files: [file] })) { await navigator.share({ files: [file], title: `星图年报 ${year}` }); return; } } catch (err) { if (err?.name === 'AbortError') return; }
          const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 1500); toast('图片已保存');
        }, 'image/png');
      }
      if (e.target.closest('.yr-go')) return go(1);
      if (sx !== null && Math.abs(e.clientX - sx) > 60) return go(e.clientX < sx ? 1 : -1);
      go(e.clientX > innerWidth * .33 ? 1 : -1);
    });
    show();
  }
  // Dec / Jan, once per report year, with ≥ 3 real accounts: a toast offering the report (instead of the weekly 小提示)
  function yearInvite() {
    const now = new Date(), m = now.getMonth();
    if ((m !== 11 && m !== 0) || tourOn()) return false;
    const y = yrDefaultYear(now), k = 'atlas.year.invited.' + y;
    if (localStorage.getItem(k) || state.accounts.filter(a => !isDemo(a)).length < 3) return false;
    localStorage.setItem(k, '1');
    toast(`你的 ${y} 星图年报生成好了`, { label: '去看看', fn: () => openYearReport(y) });
    return true;
  }

  // ---------- boot ----------
  if (state) remember();
  if (!state) {
    state = { identities: [], accounts: [] }; save();
    if (!localStorage.getItem('atlas.demoAsked') && !localStorage.getItem('atlas.tourDone')) { localStorage.setItem('atlas.demoAsked', '1'); setTimeout(() => Tour.start(true), 900); }
  }
  if (adoptLegacyDemo()) save();
  // pictures of cards deleted on an earlier visit (kept until then so 撤销 could bring them back)
  try { const live = new Set(state.identities.map(i => i.pic).filter(Boolean)); Object.keys(localStorage).filter(k => k.startsWith('atlas.pic.') && !live.has(k.slice(10))).forEach(k => localStorage.removeItem(k)); } catch {}
  // 2.4: Apple login cards become the email / phone they are (ids kept, silent, lossless). A copy of the
  // data from before is kept once in atlas.v1.pre24, the way the apps keep atlas.prev.json.
  if (state.identities.some(i => i.type === 'login' && i.provider === 'apple') || dupCount24(state)) {
    if (!localStorage.getItem('atlas.v1.pre24')) try { localStorage.setItem('atlas.v1.pre24', JSON.stringify(state)); } catch {}
  }
  if (autoFix24(state)) save();
  // duplicates are merged only after a yes, asked once per version
  function askMerge24() {
    const n = dupCount24(state);
    if (!n || !hasReal() || tourOn() || localStorage.getItem('atlas.merge24') === 'no' || sheet.classList.contains('open')) return;
    openSheet(`<div class="sheet-body"><div class="alert"><h3>合并重复的身份</h3><p>发现 ${n} 个重复的身份，合并后关系图更清晰，数据不会丢。</p></div>
      <div class="alert-actions"><button id="mOk" style="font-weight:600">合并</button><button id="mNo">暂不</button></div></div>`, { kind: 'confirm' });
    setTimeout(() => {
      $('#mOk').onclick = () => { snap(); const k = mergeDups24(state); save(); setKind(ui.kind); closeSheet(); render(); undoToast(`已合并 ${k} 个重复的身份`); };
      $('#mNo').onclick = () => { localStorage.setItem('atlas.merge24', 'no'); closeSheet(); };
    }, 0);
  }
  setTimeout(askMerge24, 1200);
  if (!state.identities.some(i => i.type === ui.kind)) { const t = state.identities.find(i => KINDS.includes(i.type)); if (t) ui.kind = t.type; }

  // 小提示: at most once a week, the card that hasn't had a new site in two weeks or more
  function nudge() {
    const now = Date.now(), last = +localStorage.getItem('atlas.nudgeAt') || 0;
    if (now - last < 7 * DAY || !hasReal() || tourOn() || !localStorage.getItem('atlas.tourDone') && !localStorage.getItem('atlas.demoAsked')) return;
    const demoIds = demoIdSet();
    let pick = null, oldest = Infinity;
    for (const i of state.identities) {
      if (demoIds.has(i.id)) continue;
      const ts = state.accounts.filter(a => a.identityIds.includes(i.id)).map(a => a.createdAt || 0);
      if (!ts.length) continue;
      const t = Math.max(...ts);
      if (t < oldest) { oldest = t; pick = i; }
    }
    if (!pick || now - oldest < 14 * DAY) return;
    localStorage.setItem('atlas.nudgeAt', String(now));
    toast('好久没来记录新账号啦，要不要来看看呢～');   // plain text only: no address, number or name on screen
  }
  setTimeout(() => { if (!yearInvite()) nudge(); }, 2500);
  { const m = $('#yrMenu'); if (m) m.textContent = `${yrDefaultYear()} 星图年报`; }

  paintTheme(); render(); Sync.init(); Sync.listeners.forEach(f => f());
  const first = cur();
  $('#glow').style.setProperty('--accent', first ? ic(first) : '#3a3a3c'); glowColor = first ? ic(first) : '#3a3a3c';
  // one orchestrated entrance: the cards deal in from the right
  const W = $('#wallet'); W.style.scrollSnapType = 'none';
  const deal = $$('#wallet .wcard').map((c, k) => c.animate([{ translate: '60px 0', opacity: 0 }, { translate: '0 0', opacity: 1 }], { duration: 800, delay: 80 + k * 70, easing: 'cubic-bezier(.32,.72,0,1)', fill: 'backwards' }).finished);
  Promise.allSettled(deal).then(() => { W.style.scrollSnapType = ''; const c = $$('.wcard', W)[ui.active]; if (c && ui.tab === 'home') W.scrollLeft = cardX(W, c); if (geo) geo.ok = false; coverflow(); });
})();
