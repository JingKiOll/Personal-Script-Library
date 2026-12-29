// ==UserScript==
// @name         B站直播间点赞-双模式
// @namespace    http://tampermonkey.net/
// @version      1.1
// @description  默认模拟点击，面板按钮可手动切换模拟/API；两种直播间通用；单例面板
// @author       你
// @match        https://live.bilibili.com/*
// @grant        none
// ==/UserScript==

(function () {
    'use strict';

    // =====================================================================
    // 常用参数配置（所有要改的参数都集中在这一段，不用往下翻）
    // =====================================================================
    // ① 默认点赞方式：'click' = 模拟点击，'api' = API 接口。
    //    每次刷新页面后按这里重置；页面运行时可点面板上的「模拟 / API」按钮手动切换。
    const DEFAULT_MODE      = 'click';

    // ② 模拟点击参数
    const CLICK_INTERVAL    = 600;  // 模拟点击间隔（毫秒）
    const CLICK_MAX_COUNT   = 310;    // 模拟点击累计上限：0 = 不限次数

    // ③ API 点赞参数
    const API_INTERVAL      = 2000; // API 点赞间隔（毫秒）
    const API_MAX_COUNT     = 300;  // API 成功点赞累计上限

    // ④ 面板位置与外观
    const AUTO_POSITION     = true; // true = 贴在点赞行上方；false = 固定在右下角
    const FIXED_BOTTOM      = 30;   // AUTO_POSITION=false 时距底部像素
    const FIXED_RIGHT       = 30;   // AUTO_POSITION=false 时距右侧像素
    const SHOW_TEST_BTN     = false;// 是否显示「测1次」调试按钮
    const HIDE_ON_FULLSCREEN = true;// 全屏时是否隐藏面板（原生全屏 + B站网页全屏）
    const PANEL_STYLE =
        'position:fixed;bottom:30px;right:30px;z-index:10000;' +
        'background:#fb7299;color:white;padding:10px 18px;border-radius:25px;' +
        'font-size:14px;font-family:Arial,sans-serif;cursor:pointer;' +
        'box-shadow:0 4px 15px rgba(0,0,0,0.3);display:flex;align-items:center;' +
        'gap:8px;user-select:none;transition:all 0.3s';
    // =====================================================================

    // ===== 内部常量与面板归属（一般不用改）=====
    // 活动页外层是空壳，播放器/控制栏在 /blanc/<id>?liteVersion=true 的 iframe 里，
    // 所以哪个 frame 有控制栏/播放器，就由哪个 frame 建面板。
    const PANEL_ID = 'bili-like-dual';
    const TOKEN = '__biliLikeDualOwner';
    const FRAME_FEATURES =
        '#control-panel-ctnr-box, .like-btn, [data-event-name*="dianzan"], ' +
        '[data-type*="dianzan"], .bili-video-player, #live-player, ' +
        '.player-container, .room-player, .web-player';

    let bootDelay = 0;
    try { if (window.top === window.self) bootDelay = 1500; } catch (e) {}

    function hasFeature() { return !!document.querySelector(FRAME_FEATURES); }
    function canBuild() {
        try { if (window.top[TOKEN]) return false; } catch (e) {}
        return hasFeature();
    }
    function claimOwner() {
        try {
            if (window.top[TOKEN]) return false;
            window.top[TOKEN] = true;
        } catch (e) {}
        return true;
    }

    let timer = null;
    let running = false;
    let panel = null;
    let count = 0;
    let mode = DEFAULT_MODE === 'api' ? 'api' : 'click'; // 当前模式：只手动切换，不自动识别
    let cachedAnchor = '';
    let cachedRoomId = '';
    let lastMissLogAt = 0;
    let apiFailStreak = 0;

    function modeLabel() { return mode === 'api' ? 'API' : '模拟'; }

    function renderModeSwitch() {
        const btn = document.getElementById('like-mode-switch');
        if (btn) {
            btn.textContent = modeLabel();
            btn.title = mode === 'api'
                ? '当前：API 点赞（点击切换为模拟点击）'
                : '当前：模拟点击（点击切换为 API 点赞）';
        }
    }

    function toggleMode() {
        mode = (mode === 'api') ? 'click' : 'api';
        renderModeSwitch();
        console.log('[点赞] 已手动切换为：' + modeLabel() + '模式');
        // 运行中切换时，让下一轮尽快按新模式的间隔执行
        if (running && timer) {
            clearTimeout(timer);
            timer = setTimeout(loop, intervalForCurrentMode());
        }
    }

    function cookie(name) {
        const m = document.cookie.match(new RegExp('(^|; )' + name + '=([^;]*)'));
        return m ? decodeURIComponent(m[2]) : '';
    }

    function roomIdFromUrl() {
        const m = location.pathname.match(/\/(\d+)/);
        if (m) return m[1];
        try {
            if (window.BilibiliLive && window.BilibiliLive.ROOMID) {
                return String(window.BilibiliLive.ROOMID);
            }
        } catch (e) {}
        return '';
    }

    // 计数：纯内存变量。模拟/API 共用一个面板计数；停止再开不清零，刷新归零。
    function renderCount() {
        const c = document.getElementById('like-counter');
        if (c) c.textContent = count;
    }

    // ============ 模拟点击 ============
    function findLikeButton(doc) {
        const root = doc || document;
        const selectors = [
            '.like-btn[data-event-name="dianzan.0.show"]',
            '.like-btn',
            '[data-event-name="dianzan.0.show"]',
            '[data-type="dianzan.0.show"]',
            '[class*="like-btn"]'
        ];
        for (const sel of selectors) {
            const list = root.querySelectorAll(sel);
            for (const el of list) {
                try {
                    const r = el.getBoundingClientRect();
                    const cs = (el.ownerDocument.defaultView || window).getComputedStyle(el);
                    if (r.width > 0 && r.height > 0 && cs.display !== 'none' && cs.visibility !== 'hidden') {
                        return el;
                    }
                } catch (e) {}
            }
        }
        return null;
    }

    function clickOnce() {
        const btn = findLikeButton(document);
        if (!btn) {
            const now = Date.now();
            if (now - lastMissLogAt > 10000) {
                lastMissLogAt = now;
                console.warn('[点赞][模拟] 当前 frame 未找到可见的点赞按钮，本轮跳过（不会自动改走 API），继续等待');
            }
            return false;
        }
        lastMissLogAt = 0;
        try {
            // 只触发一次 click：B站原生按钮内部会自行攒批 click_time 并做 WBI 签名上报。
            btn.click();
            count++;
            renderCount();
            return true;
        } catch (e) {
            console.error('[点赞][模拟] 点击异常:', e);
            return false;
        }
    }

    // ============ API 点赞 ============
    async function getAnchorUid(roomId) {
        if (cachedAnchor && cachedRoomId === roomId) return cachedAnchor;
        const btns = document.querySelectorAll('.like-btn[data-report], [data-event-name="dianzan.0.show"][data-report]');
        for (const b of btns) {
            try {
                const rep = JSON.parse(b.getAttribute('data-report'));
                if (rep.up_id) {
                    cachedAnchor = String(rep.up_id);
                    cachedRoomId = roomId;
                    return cachedAnchor;
                }
            } catch (e) {}
        }
        try {
            if (window.BilibiliLive && window.BilibiliLive.ANCHOR_UID) {
                cachedAnchor = String(window.BilibiliLive.ANCHOR_UID);
                cachedRoomId = roomId;
                return cachedAnchor;
            }
        } catch (e) {}
        try {
            const res = await fetch('https://api.live.bilibili.com/room/v1/Room/room_init?id=' + roomId, {
                credentials: 'include', headers: { 'accept': 'application/json' }
            });
            const j = await res.json();
            if (j && j.code === 0 && j.data && j.data.uid) {
                cachedAnchor = String(j.data.uid);
                cachedRoomId = roomId;
                return cachedAnchor;
            }
        } catch (e) {}
        return '';
    }

    async function apiLikeOnce(showLog) {
        const csrf = cookie('bili_jct'), myUid = cookie('DedeUserID'), roomId = roomIdFromUrl();
        if (!csrf || !myUid) { if (showLog) console.error('[点赞][API] 未登录或缺 cookie'); return false; }
        if (!roomId) { if (showLog) console.error('[点赞][API] 取不到房间号'); return false; }
        const anchor = await getAnchorUid(roomId);
        if (!anchor) { if (showLog) console.error('[点赞][API] 取不到主播UID'); return false; }
        const body = new URLSearchParams();
        body.append('click_time', '1');
        body.append('room_id', roomId);
        body.append('uid', myUid);
        body.append('anchor_id', anchor);
        body.append('csrf_token', csrf);
        body.append('csrf', csrf);
        body.append('visit_id', '');
        try {
            const res = await fetch(
                'https://api.live.bilibili.com/xlive/app-ucenter/v1/like_info_v3/like/likeReportV3',
                {
                    method: 'POST', mode: 'cors', credentials: 'include',
                    headers: {
                        'accept': 'application/json, text/plain, */*',
                        'content-type': 'application/x-www-form-urlencoded'
                    },
                    referrer: location.href, body: body.toString()
                }
            );
            const data = await res.json();
            if (showLog) console.log('[点赞][API] 单次结果:', data);
            return !!(data && data.code === 0);
        } catch (e) {
            console.error('[点赞][API] 请求失败:', e);
            return false;
        }
    }

    async function tick() {
        if (mode === 'api') {
            if (count >= API_MAX_COUNT) { stop('达到 API 上限 ' + API_MAX_COUNT); return; }
            const ok = await apiLikeOnce(false);
            if (ok) {
                count++;
                apiFailStreak = 0;
                renderCount();
            } else {
                apiFailStreak++;
                if (apiFailStreak === 1 || apiFailStreak % 10 === 0) {
                    console.warn('[点赞][API] 本次请求未成功（连续失败 ' + apiFailStreak + ' 次），定时器继续运行');
                }
            }
        } else {
            if (CLICK_MAX_COUNT > 0 && count >= CLICK_MAX_COUNT) {
                stop('达到模拟点击上限 ' + CLICK_MAX_COUNT);
                return;
            }
            clickOnce();
        }
    }

    function intervalForCurrentMode() {
        return mode === 'api' ? API_INTERVAL : CLICK_INTERVAL;
    }

    async function loop() {
        if (!running) return;
        const t0 = Date.now();
        await tick();
        if (!running) return;
        const delay = Math.max(100, intervalForCurrentMode() - (Date.now() - t0));
        timer = setTimeout(loop, delay);
    }

    function setUI(on) {
        const ico = document.getElementById('like-btn-icon');
        const txt = document.getElementById('like-btn-text');
        if (ico) ico.textContent = on ? '❤️' : '🤍';
        if (txt) txt.textContent = on ? '停止' : '开始';
        if (panel) panel.style.background = on ? '#00a1d6' : '#fb7299';
    }

    function stop(reason) {
        running = false;
        if (timer) { clearTimeout(timer); timer = null; }
        console.log('[点赞] 已停止：' + reason + '，累计 ' + count + ' 次');
        setUI(false);
    }

    function start() {
        if (running) return;
        running = true;
        console.log('[点赞] 开始（' + modeLabel() + '模式），间隔 ' + intervalForCurrentMode() + 'ms，累计 ' + count);
        setUI(true);
        loop();
    }

    function host() {
        return document.fullscreenElement || document.body || document.documentElement;
    }

    // ---------- 全屏隐藏 ----------
    let normalDisplay = 'flex';
    function isNativeFullscreen() {
        try { if (document.fullscreenElement) return true; } catch (e) {}
        try { if (window.top.document.fullscreenElement) return true; } catch (e) {}
        return false;
    }
    function isWebFullscreen() {
        const players = document.querySelectorAll(
            '.bili-video-player, #live-player, .player-container, .room-player, .web-player'
        );
        for (const el of players) {
            try {
                const cs = getComputedStyle(el), r = el.getBoundingClientRect();
                if (cs.position === 'fixed' && r.width >= innerWidth - 4 && r.height >= innerHeight - 4) return true;
            } catch (e) {}
        }
        return false;
    }
    function syncFullscreen() {
        if (!panel) return;
        const hide = HIDE_ON_FULLSCREEN && (isNativeFullscreen() || isWebFullscreen());
        panel.style.display = hide ? 'none' : normalDisplay;
    }

    // ---------- 面板位置：贴点赞行上方、避开弹幕输入框 ----------
    function placePanel() {
        if (!panel) return;
        if (!AUTO_POSITION) {
            panel.style.left = 'auto'; panel.style.top = 'auto';
            panel.style.right = FIXED_RIGHT + 'px'; panel.style.bottom = FIXED_BOTTOM + 'px';
            return;
        }
        let anchorTop = null;
        const like = findLikeButton(document);
        if (like) {
            let row = like.parentElement;
            for (let i = 0; i < 3 && row; i++) {
                const cs = getComputedStyle(row);
                if ((cs.display.indexOf('flex') >= 0 || cs.display.indexOf('grid') >= 0) && row.children.length >= 2) break;
                row = row.parentElement;
            }
            const r = (row || like).getBoundingClientRect();
            if (r.height > 0) anchorTop = r.top;
        }
        if (anchorTop === null) {
            const box = document.querySelector('#control-panel-ctnr-box');
            if (box) { const r = box.getBoundingClientRect(); if (r.height > 0 && r.height < 300) anchorTop = r.top; }
        }
        let bottom = anchorTop !== null ? Math.max(16, Math.round(window.innerHeight - anchorTop + 8)) : 140;
        const w = panel.offsetWidth || 200, h = panel.offsetHeight || 40;
        const inputs = document.querySelectorAll(
            '#control-panel-ctnr-box input, #control-panel-ctnr-box textarea, #control-panel-ctnr-box [contenteditable="true"]'
        );
        for (const inp of inputs) {
            const ir = inp.getBoundingClientRect();
            if (ir.width < 40 || ir.height < 10) continue;
            const pr = {
                left: window.innerWidth - 30 - w, right: window.innerWidth - 30,
                top: window.innerHeight - bottom - h, bottom: window.innerHeight - bottom
            };
            const overlap = !(pr.right < ir.left || pr.left > ir.right || pr.bottom < ir.top || pr.top > ir.bottom);
            if (overlap) bottom = Math.min(Math.max(bottom, window.innerHeight - ir.top + 8), window.innerHeight - h - 10);
        }
        panel.style.position = 'fixed';
        panel.style.left = 'auto';
        panel.style.top = 'auto';
        panel.style.right = '30px';
        panel.style.bottom = bottom + 'px';
        panel.style.zIndex = '10000';
    }

    function buildPanel() {
        const exist = document.getElementById(PANEL_ID);
        if (exist) { panel = exist; renderModeSwitch(); return; }

        panel = document.createElement('div');
        panel.id = PANEL_ID;
        panel.style.cssText = PANEL_STYLE;
        panel.innerHTML =
            '<span id="like-btn-icon">🤍</span>' +
            '<span id="like-btn-text">开始点赞</span>' +
            '<span id="like-mode-switch" title="" style="display:inline-block;min-width:34px;box-sizing:border-box;text-align:center;background:rgba(0,0,0,0.2);padding:3px 8px;border-radius:12px;font-size:12px;font-weight:bold;cursor:pointer">模拟</span>' +
            '<span id="like-counter" title="点击可清零计数" style="background:rgba(255,255,255,0.25);padding:3px 8px;border-radius:12px;font-size:12px;font-weight:bold">0</span>' +
            (SHOW_TEST_BTN ? '<span id="bili-like-test" style="background:rgba(255,255,255,0.25);padding:3px 8px;border-radius:12px;font-size:12px">测1次</span>' : '');
        host().appendChild(panel);
        normalDisplay = getComputedStyle(panel).display || 'flex';
        renderCount();
        renderModeSwitch();
        placePanel();
        syncFullscreen();

        const switchBtn = document.getElementById('like-mode-switch');
        switchBtn.addEventListener('mouseenter', function () { switchBtn.style.background = 'rgba(0,0,0,0.35)'; });
        switchBtn.addEventListener('mouseleave', function () { switchBtn.style.background = 'rgba(0,0,0,0.2)'; });

        panel.addEventListener('click', function (e) {
            if (e.target.id === 'bili-like-test') {
                e.stopPropagation();
                if (mode === 'api') apiLikeOnce(true);
                else console.log('[点赞][模拟] 测1次结果:', clickOnce());
                return;
            }
            if (e.target.id === 'like-counter') {
                e.stopPropagation();
                if (confirm('把点赞计数归零？')) { count = 0; renderCount(); }
                return;
            }
            if (e.target.id === 'like-mode-switch') {
                e.stopPropagation();
                toggleMode();
                return;
            }
            if (running) stop('手动停止');
            else start();
        });
        console.log('[点赞] 双模式面板已就绪（默认 ' + modeLabel() + '，frame: ' + location.pathname + '）');
    }

    // 每秒维护面板位置与全屏状态
    setInterval(function () {
        const mine = document.getElementById(PANEL_ID);
        if (mine) {
            panel = mine;
            if (mine.parentElement !== host()) host().appendChild(mine);
            renderModeSwitch();
            placePanel();
            syncFullscreen();
        } else if (canBuild() && claimOwner()) {
            buildPanel();
        }
    }, 1000);
    document.addEventListener('fullscreenchange', syncFullscreen);
    try { window.top.document.addEventListener('fullscreenchange', syncFullscreen); } catch (e) {}
    window.addEventListener('resize', function () { placePanel(); syncFullscreen(); });

    function boot() {
        setTimeout(function () {
            if (canBuild() && claimOwner()) buildPanel();
        }, bootDelay);
    }
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
    else boot();
})();
