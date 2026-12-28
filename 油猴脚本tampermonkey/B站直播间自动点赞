// ==UserScript==
// @name         B站直播间点赞-API版
// @namespace    http://tampermonkey.net/
// @version      5.6
// @description  单例面板；纯内存计数（同原版）；调接口点赞；贴点赞行定位
// @author       你
// @match        https://live.bilibili.com/*
// @grant        none
// ==/UserScript==

(function () {
    'use strict';

    // ===== 面板归属：哪个 frame 有控制栏，就由哪个 frame 建面板 =====
    // 活动页把播放器放进 iframe（liteVersion=true），顶层是空壳；
    // 若只在顶层建面板，会被 iframe 盖住而看不见。
    // 所以每个 frame 都运行，但只有含控制栏的 frame 才建面板；
    // 用 window.top 上的占用锁保证全页只有一个面板。
    const TOKEN = '__biliLikeV56Owner';
    // 控制栏特征：活动页皮肤未必有 .like-btn，所以多列几种容器/播放器特征
    const FRAME_FEATURES =
        '#control-panel-ctnr-box, .like-btn, [data-event-name*="dianzan"], ' +
        '[data-type*="dianzan"], .bili-video-player, #live-player, ' +
        '.player-container, .room-player, .web-player';
    // 顶层空壳让 iframe 先抢；iframe 立即，顶层延迟 1.5 秒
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

    const LIKE_INTERVAL = 2000;
    const MAX_CLICKS    = 300;
    const PANEL_ID      = "bili-like-v56";

    // ============ 可手动修改区（想改样式/位置，只改这一段）============
    // ① 按钮外观：这是原始脚本的样式，直接改这段 CSS 即可
    const PANEL_STYLE =
        "position:fixed;bottom:30px;right:30px;z-index:10000;" +
        "background:#fb7299;color:white;padding:10px 18px;border-radius:25px;" +
        "font-size:14px;font-family:Arial,sans-serif;cursor:pointer;" +
        "box-shadow:0 4px 15px rgba(0,0,0,0.3);display:flex;align-items:center;" +
        "gap:8px;user-select:none;transition:all 0.3s";
    // ② 固定位置：AUTO_POSITION=false 时按这两个值摆放（原版就是 30/30）
    const FIXED_BOTTOM = 30;
    const FIXED_RIGHT  = 30;
    // ③ true=沿用「改版」算法贴在点赞行上方；false=用上面的固定位置
    const AUTO_POSITION = true;
    // ④ 是否显示「测1次」调试按钮（原版没有，默认关）
    const SHOW_TEST_BTN = false;
    // ⑤ 全屏时隐藏面板（原生全屏 + B站网页全屏都覆盖）
    const HIDE_ON_FULLSCREEN = true;
    // ================================================================

    let timer = null;
    let panel = null;
    let cachedAnchor = "";
    let count = 0;

    function cookie(name) {
        const m = document.cookie.match(new RegExp("(^|; )" + name + "=([^;]*)"));
        return m ? decodeURIComponent(m[2]) : "";
    }
    function roomIdFromUrl() {
        const m = location.pathname.match(/\/(\d+)/);
        return m ? m[1] : "";
    }
    // 计数：与原始脚本一致——纯内存变量。页面运行期间累加，停止再开不清零，
    // 刷新页面即归零；不写 localStorage，不产生任何持久化数据。
    function renderCount() { const c = document.getElementById("like-counter"); if (c) c.textContent = count; }

    async function getAnchorUid(roomId, showLog) {
        if (cachedAnchor) return cachedAnchor;
        const btns = document.querySelectorAll('.like-btn[data-report], [data-event-name="dianzan.0.show"][data-report]');
        for (const b of btns) {
            try { const rep = JSON.parse(b.getAttribute("data-report"));
                if (rep.up_id) { cachedAnchor = String(rep.up_id); return cachedAnchor; }
            } catch (e) {}
        }
        if (window.BilibiliLive && BilibiliLive.ANCHOR_UID) {
            cachedAnchor = String(BilibiliLive.ANCHOR_UID); return cachedAnchor;
        }
        try {
            const res = await fetch("https://api.live.bilibili.com/room/v1/Room/room_init?id="+roomId,
                { credentials:"include", headers:{ "accept":"application/json" } });
            const j = await res.json();
            if (j && j.code===0 && j.data && j.data.uid) { cachedAnchor = String(j.data.uid); return cachedAnchor; }
        } catch (e) {}
        return "";
    }

    async function likeOnce(showLog) {
        const csrf = cookie("bili_jct"), myUid = cookie("DedeUserID"), roomId = roomIdFromUrl();
        if (!csrf || !myUid) { console.error("[点赞] 未登录或缺 cookie"); return false; }
        if (!roomId) { console.error("[点赞] 取不到房间号"); return false; }
        const anchor = await getAnchorUid(roomId, showLog);
        if (!anchor) { console.error("[点赞] 取不到主播UID"); return false; }
        const body = new URLSearchParams();
        body.append("click_time","1"); body.append("room_id",roomId); body.append("uid",myUid);
        body.append("anchor_id",anchor); body.append("csrf_token",csrf); body.append("csrf",csrf);
        body.append("visit_id","");
        try {
            const res = await fetch(
                "https://api.live.bilibili.com/xlive/app-ucenter/v1/like_info_v3/like/likeReportV3",
                { method:"POST", mode:"cors", credentials:"include",
                  headers:{ "accept":"application/json, text/plain, */*",
                            "content-type":"application/x-www-form-urlencoded" },
                  referrer:location.href, body:body.toString() });
            const data = await res.json();
            if (showLog) console.log("[点赞] 单次结果:", data);
            return data && data.code===0;
        } catch (e) { console.error("[点赞] 请求失败:", e); return false; }
    }

    async function tick() {
        if (count >= MAX_CLICKS) { stop("达到上限 "+MAX_CLICKS); return; }
        const ok = await likeOnce(false);
        if (ok) { count++; renderCount(); }
        else if (count===0) console.warn("[点赞] 请求未成功，点测1次看详情");
    }

    function setUI(on) {
        const ico=document.getElementById("like-btn-icon"), txt=document.getElementById("like-btn-text");
        if (ico) ico.textContent = on ? "❤️" : "🤍";
        if (txt) txt.textContent = on ? "停止" : "开始";
        if (panel) panel.style.background = on ? "#00a1d6" : "#fb7299";
    }
    function stop(reason) {
        if (timer) { clearInterval(timer); timer=null; }
        console.log("[点赞] 已停止："+reason+"，累计 "+count+" 次");
        setUI(false);
    }
    function host() { return document.fullscreenElement || document.documentElement; }

    // ---------- 全屏时隐藏面板 ----------
    let normalDisplay = 'flex';
    // 原生全屏：本 frame 或顶层 frame 的 fullscreenElement
    function isNativeFullscreen() {
        try { if (document.fullscreenElement) return true; } catch (e) {}
        try { if (window.top.document.fullscreenElement) return true; } catch (e) {}
        return false;
    }
    // B站「网页全屏」：播放器变成 fixed 且铺满视口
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
    function isFullscreen() {
        if (!HIDE_ON_FULLSCREEN) return false;
        return isNativeFullscreen() || isWebFullscreen();
    }
    function syncFullscreen() {
        if (!panel) return;
        panel.style.display = isFullscreen() ? 'none' : normalDisplay;
    }

    // 默认位置：沿用「改版」算法，贴点赞行上方、避开弹幕输入框
    function placePanel() {
        if (!panel) return;
        if (!AUTO_POSITION) {
            panel.style.left="auto"; panel.style.top="auto";
            panel.style.right=FIXED_RIGHT+"px"; panel.style.bottom=FIXED_BOTTOM+"px";
            return;
        }
        let anchorTop = null;
        let like = null;
        const likes = document.querySelectorAll('.like-btn[data-event-name="dianzan.0.show"], .like-btn');
        for (const el of likes) { const r0=el.getBoundingClientRect(); if (r0.height>0&&r0.width>0) { like=el; break; } }
        if (like) {
            let row = like.parentElement;
            for (let i=0;i<3&&row;i++) {
                const cs=getComputedStyle(row);
                if ((cs.display.indexOf("flex")>=0||cs.display.indexOf("grid")>=0) && row.children.length>=2) break;
                row=row.parentElement;
            }
            const r=(row||like).getBoundingClientRect(); if (r.height>0) anchorTop=r.top;
        }
        if (anchorTop===null) {
            const box=document.querySelector("#control-panel-ctnr-box");
            if (box) { const r=box.getBoundingClientRect(); if (r.height>0&&r.height<300) anchorTop=r.top; }
        }
        let bottom = anchorTop!==null ? Math.max(16, Math.round(window.innerHeight-anchorTop+8)) : 140;
        const w=panel.offsetWidth||180, h=panel.offsetHeight||40;
        const inputs=document.querySelectorAll('#control-panel-ctnr-box input, #control-panel-ctnr-box textarea, #control-panel-ctnr-box [contenteditable="true"]');
        for (const inp of inputs) {
            const ir=inp.getBoundingClientRect(); if (ir.width<40||ir.height<10) continue;
            const pr={ left:window.innerWidth-30-w, right:window.innerWidth-30,
                       top:window.innerHeight-bottom-h, bottom:window.innerHeight-bottom };
            const overlap=!(pr.right<ir.left||pr.left>ir.right||pr.bottom<ir.top||pr.top>ir.bottom);
            if (overlap) bottom=Math.min(Math.max(bottom, window.innerHeight-ir.top+8), window.innerHeight-h-10);
        }
        panel.style.position="fixed"; panel.style.left="auto"; panel.style.top="auto";
        panel.style.right="30px"; panel.style.bottom=bottom+"px"; panel.style.zIndex="10000";
    }

    function buildPanel() {
        const exist = document.getElementById(PANEL_ID);
        if (exist) { panel = exist; return; }

        panel = document.createElement("div");
        panel.id = PANEL_ID;
        panel.style.cssText = PANEL_STYLE;
        panel.innerHTML =
            '<span id="like-btn-icon">🤍</span>'+
            '<span id="like-btn-text">开始点赞</span>'+
            '<span id="like-counter" style="background:rgba(255,255,255,0.25);padding:3px 8px;border-radius:12px;font-size:12px;font-weight:bold">0</span>'+
            (SHOW_TEST_BTN ? '<span id="bili-like-test" style="background:rgba(255,255,255,0.25);padding:3px 8px;border-radius:12px;font-size:12px">测1次</span>' : '');
        host().appendChild(panel);
        normalDisplay = getComputedStyle(panel).display || 'flex';
        renderCount(); placePanel(); syncFullscreen();

        panel.addEventListener("click", function(e){
            if (e.target.id==="bili-like-test") { e.stopPropagation(); likeOnce(true); return; }
            if (e.target.id==="like-counter") {
                e.stopPropagation();
                if (confirm("把点赞计数归零？")) { count=0; renderCount(); }
                return;
            }
            if (timer) { stop("手动停止"); return; }
            renderCount();
            console.log("[点赞] 开始，间隔 "+(LIKE_INTERVAL/1000)+" 秒；累计 "+count);
            tick(); timer=setInterval(tick, LIKE_INTERVAL); setUI(true);
        });
        console.log("[点赞] v5.6 面板已就绪（应只有一个，标记 v5.6），累计:", count);
    }

    // 定时：只有归属 frame 维护面板；控制栏晚出现的轮询等待
    setInterval(function(){
        const mine = document.getElementById(PANEL_ID);
        if (mine) {
            panel = mine;
            if (mine.parentElement !== host()) host().appendChild(mine);
            placePanel(); syncFullscreen();
        } else if (canBuild() && claimOwner()) {
            buildPanel();
        }
    }, 1000);
    document.addEventListener('fullscreenchange', syncFullscreen);
    try { window.top.document.addEventListener('fullscreenchange', syncFullscreen); } catch (e) {}
    window.addEventListener("resize", function(){ placePanel(); syncFullscreen(); });

    function boot(){
        setTimeout(function(){
            if (canBuild() && claimOwner()) buildPanel();
        }, bootDelay);
    }
    if (document.readyState==='loading') document.addEventListener('DOMContentLoaded', boot);
    else boot();
})();
