// 手边 Android 版 · 界面改版原型交互
(function () {
  var ICONS = {
    calculator: '<rect x="5" y="3" width="14" height="18" rx="3"/><path d="M8 8h8"/><path d="M8 13h2M14 13h2M8 17h2M14 17h2"/>',
    calendar: '<rect x="4" y="5" width="16" height="15" rx="3"/><path d="M4 10h16M8 3v4M16 3v4"/>',
    currency: '<circle cx="12" cy="12" r="8"/><path d="M9 9.5c0-1.3 1.3-2 3-2s3 .8 3 2-1.3 2-3 2-3 .8-3 2 1.3 2 3 2 3-.8 3-2"/><path d="M12 6v12"/>',
    qr: '<rect x="5" y="5" width="5" height="5" rx="1"/><rect x="14" y="5" width="5" height="5" rx="1"/><rect x="5" y="14" width="5" height="5" rx="1"/><path d="M14 14h2v2M18 18h1M14 18h1M18 14h1"/>',
    mergePdf: '<rect x="4" y="3" width="11" height="15" rx="2"/><rect x="9" y="6" width="11" height="15" rx="2"/><path d="M12 12h5M12 15h5"/>',
    pdfTools: '<path d="M7 3h7l4 4v14H7z"/><path d="M14 3v4h4"/><path d="M10 12h5M10 16h5"/>',
    imagesToPdf: '<rect x="3.5" y="5" width="17" height="14" rx="3"/><circle cx="9" cy="10" r="1.6"/><path d="M4 17l4.5-4 3 2.6 2.5-2.2L20 17"/>',
    markdown: '<rect x="3" y="6" width="18" height="12" rx="3"/><path d="M7 15V9l3 3 3-3v6"/><path d="M16 9v6M14 13l2 2 2-2"/>',
    ocr: '<rect x="4" y="4" width="16" height="14" rx="2"/><path d="M8 8h5M8 12h8"/>',
    health: '<path d="M12 20s-7-4.6-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.4-7 10-7 10z"/>',
    parcel: '<path d="M4 8l8-4 8 4v8l-8 4-8-4z"/><path d="M4 8l8 4 8-4"/><path d="M12 12v8"/>',
    meeting: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M6 11a6 6 0 0 0 12 0"/><path d="M12 17v4M9 21h6"/>',
    idPhoto: '<rect x="6" y="3" width="12" height="18" rx="3"/><circle cx="12" cy="10" r="2.4"/><path d="M8.5 17c.8-1.6 2-2.2 3.5-2.2s2.7.6 3.5 2.2"/>',
    ofd: '<path d="M7 3h7l4 4v14H7z"/><path d="M14 3v4h4"/><circle cx="12" cy="14" r="2.6"/>'
  };

  var TOOLS = [
    { id: "calculator", name: "计算器", desc: "四则运算 · 括号 · 百分比", group: "日常" },
    { id: "calendar", name: "日历", desc: "公历 · 农历 · 节气", group: "日常" },
    { id: "currency", name: "货币换算", desc: "实时汇率 · 离线缓存", group: "日常" },
    { id: "qr", name: "二维码", desc: "文字 / 链接生成 PNG", group: "日常" },
    { id: "mergePdf", name: "合并 PDF", desc: "多个 PDF 排序合并", group: "文件" },
    { id: "pdfTools", name: "PDF 工具", desc: "提取 · 删除 · 旋转页面", group: "文件" },
    { id: "imagesToPdf", name: "图片转 PDF", desc: "JPG / PNG 每张一页", group: "文件" },
    { id: "ofd", name: "OFD 转换", desc: "OFD 转 PDF，可先预览", group: "文件" },
    { id: "ocr", name: "OCR 识字", desc: "图片 / 截图识别中英文", group: "文件" },
    { id: "health", name: "健康小助手", desc: "医学问答，可传报告文件", group: "生活" },
    { id: "parcel", name: "快递查询", desc: "单号自动识别 · 物流轨迹", group: "生活" },
    { id: "meeting", name: "会议纪要", desc: "录音 / 音频转写 Markdown", group: "生活" },
    { id: "idPhoto", name: "证件照", desc: "抠图 · 底色 · 规格裁剪", group: "生活" },
    { id: "markdown", name: "MD 编辑器", desc: "Markdown 实时预览", group: "生活" }
  ];

  var GROUPS = ["日常", "文件", "生活"];
  var state = { group: "全部", q: "" };

  function $(id) { return document.getElementById(id); }
  function svg(inner) {
    return '<svg viewBox="0 0 24 24" aria-hidden="true">' + inner + "</svg>";
  }

  // ---------- 工具首页 ----------
  function renderChips() {
    var all = ["全部"].concat(GROUPS);
    $("chips").innerHTML = all
      .map(function (g) {
        return '<button class="chip' + (g === state.group ? " active" : "") + '" data-group="' + g + '">' + g + "</button>";
      })
      .join("");
  }

  function filtered() {
    var q = state.q.trim().toLowerCase();
    return TOOLS.filter(function (t) {
      var okGroup = state.group === "全部" || t.group === state.group;
      var okQ = !q || (t.name + t.desc + t.group).toLowerCase().indexOf(q) >= 0;
      return okGroup && okQ;
    });
  }

  function renderGroups() {
    var list = filtered();
    var html = "";
    GROUPS.forEach(function (g) {
      var items = list.filter(function (t) { return t.group === g; });
      if (!items.length) return;
      html += '<section class="group"><h2 class="group-title">' + g + '<span class="group-count">' + items.length + "</span></h2>";
      html += '<div class="grid">';
      items.forEach(function (t) {
        html +=
          '<button class="tool-card" data-id="' + t.id + '" data-name="' + t.name + '">' +
          '<span class="tc-top"><span class="tc-icon">' + svg(ICONS[t.id]) + '</span><span class="tc-arrow">›</span></span>' +
          '<span class="tc-name">' + t.name + "</span>" +
          '<span class="tc-desc">' + t.desc + "</span>" +
          "</button>";
      });
      html += "</div></section>";
    });
    if (!html) {
      html = '<div class="group"><p style="margin:24px 2px;color:var(--ink3);font-size:13px">没有找到相关工具，换个词试试。</p></div>';
    }
    $("groups").innerHTML = html;
  }

  $("chips").addEventListener("click", function (e) {
    var chip = e.target.closest(".chip");
    if (!chip) return;
    state.group = chip.getAttribute("data-group");
    renderChips();
    renderGroups();
  });

  $("q").addEventListener("input", function (e) {
    state.q = e.target.value || "";
    renderGroups();
  });

  $("groups").addEventListener("click", function (e) {
    var card = e.target.closest(".tool-card");
    if (!card) return;
    var id = card.getAttribute("data-id");
    if (id === "health") {
      switchTab("health");
      return;
    }
    openTool(card.getAttribute("data-name"));
  });

  // ---------- 底部导航 ----------
  var SCREENS = { tools: "screen-tools", health: "screen-health", mine: "screen-mine" };
  function switchTab(tab) {
    document.querySelectorAll(".tab").forEach(function (b) {
      b.classList.toggle("active", b.getAttribute("data-tab") === tab);
    });
    document.querySelectorAll(".screen").forEach(function (s) { s.classList.remove("active"); });
    $(SCREENS[tab]).classList.add("active");
    $("phone").classList.remove("detail");
  }
  document.querySelectorAll(".tab").forEach(function (b) {
    b.addEventListener("click", function () { switchTab(b.getAttribute("data-tab")); });
  });

  // ---------- 工具详情 ----------
  function openTool(name) {
    document.querySelectorAll(".screen").forEach(function (s) { s.classList.remove("active"); });
    $("screen-tool").classList.add("active");
    $("phone").classList.add("detail");
    $("screen-tool").querySelector(".bar-title").textContent = name;
    $("toast").classList.remove("show");
    $("btn-convert").textContent = "转换并保存 PDF";
  }
  $("btn-back").addEventListener("click", function () { switchTab("tools"); });

  $("btn-convert").addEventListener("click", function () {
    var toast = $("toast");
    toast.textContent = "已保存到 Download/test-ofd-invoice.pdf";
    toast.classList.add("show");
    $("btn-convert").textContent = "已保存 ✓";
    setTimeout(function () { toast.classList.remove("show"); }, 2600);
  });

  // ---------- 关于弹层 ----------
  $("btn-about").addEventListener("click", function () { $("sheet-bg").classList.add("show"); });
  $("sheet-close").addEventListener("click", function () { $("sheet-bg").classList.remove("show"); });
  $("sheet-bg").addEventListener("click", function (e) {
    if (e.target === $("sheet-bg")) $("sheet-bg").classList.remove("show");
  });

  // ---------- 健康小助手 ----------
  $("send").addEventListener("click", function () {
    var input = $("msg-input");
    var text = input.value.trim();
    if (!text) return;
    input.value = "";
    var chat = $("chat");
    var me = document.createElement("div");
    me.className = "msg me";
    me.innerHTML = '<div class="bubble"></div>';
    me.querySelector(".bubble").textContent = text;
    chat.appendChild(me);
    chat.scrollTop = chat.scrollHeight;
    setTimeout(function () {
      var ai = document.createElement("div");
      ai.className = "msg ai";
      ai.innerHTML = '<div class="bubble">收到。建议先补充年龄、持续时间和有没有其他症状，我再帮你细看。</div>';
      chat.appendChild(ai);
      chat.scrollTop = chat.scrollHeight;
    }, 600);
  });
  $("msg-input").addEventListener("keydown", function (e) {
    if (e.key === "Enter") $("send").click();
  });

  $("chat").addEventListener("click", function (e) {
    var sug = e.target.closest(".sug");
    if (!sug) return;
    $("msg-input").value = sug.textContent;
    $("msg-input").focus();
  });

  renderChips();
  renderGroups();
})();
