export type LocaleNode = string | { [key: string]: LocaleNode }

const english: LocaleNode = {
  labels: {
    changeTextAlign: "Change text alignment",
    changeVerticalAlign: "Change vertical alignment",
    changeEdgeRoundness: "Change edge roundness",
    changeArrowheads: "Change arrowheads",
    goToCollaborator: "Go to a collaborator",
    enterFullscreen: "Enter fullscreen",
    embeddedContent: "Excalidraw Embedded Content",
    excalidrawLinks: "Excalidraw links",
    aiBeta: "AI Beta",
  },
  stats: {
    canvasHeading: "Canvas",
    gridStep: "Grid step",
  },
  mermaid: {
    placeholder: "Write a Mermaid diagram definition here...",
    middleStep:
      "Currently we use Mermaid as a middle step, so you'll get best results if you describe a diagram, workflow, flow chart, and similar.",
    generate: "Generate",
    describe: "Describe what you want to see...",
  },
}

const simplified: LocaleNode = {
  buttons: {
    copyLink: "复制链接",
    systemMode: "跟随系统",
  },
  commandPalette: {
    title: "命令面板",
    shortcuts: { select: "选择", confirm: "确认", close: "关闭" },
    recents: "最近使用",
    search: { placeholder: "搜索菜单和命令", noMatch: "没有匹配的命令…" },
    itemNotAvailable: "此命令不可用…",
    shortcutHint: "打开命令面板，请使用 {{shortcut}}",
  },
  element: {
    rectangle: "矩形",
    diamond: "菱形",
    ellipse: "椭圆",
    arrow: "箭头",
    line: "线条",
    freedraw: "自由书写",
    text: "文字",
    image: "图片",
    group: "编组",
    frame: "画框",
    magicframe: "线框图至代码",
    embeddable: "嵌入网页",
    selection: "选择",
    iframe: "内嵌框架",
  },
  elementLink: {
    title: "链接到对象",
    desc: "点击画布上的形状，或粘贴链接。",
    notFound: "在画布上找不到链接的对象。",
  },
  errors: {
    saveLibraryError: "无法把素材库保存到存储。请将素材库保存为本地文件，以免丢失更改。",
  },
  fontList: {
    badge: { old: "旧版" },
    sceneFonts: "此文件中的字体",
    availableFonts: "可用字体",
    empty: "没有找到字体",
  },
  helpDialog: {
    createFlowchart: "从形状创建流程图",
    navigateFlowchart: "在流程图中移动",
    cropStart: "裁剪图片",
    cropFinish: "完成图片裁剪",
  },
  hints: {
    dismissSearch: "按 Esc 关闭查找",
    arrowTool: "点击绘制多点，拖动绘制直线。再按 {{arrowShortcut}} 可切换箭头类型。",
    createFlowchart: "按住 CtrlOrCmd 和方向键，从形状创建流程图",
    enterCropEditor: "双击图片或按 Enter 进行裁剪",
    leaveCropEditor: "点击图片外部，或按 Enter 或 Esc 完成裁剪",
  },
  labels: {
    changeStroke: "更改描边颜色",
    changeBackground: "更改背景颜色",
    arrowhead_crowfoot_many: "鸦爪（多）",
    arrowhead_crowfoot_one: "鸦爪（一）",
    arrowhead_crowfoot_one_or_many: "鸦爪（一或多）",
    more_options: "更多选项",
    arrowtypes: "箭头类型",
    arrowtype_sharp: "尖角箭头",
    arrowtype_round: "曲线箭头",
    arrowtype_elbowed: "肘形箭头",
    clearCanvas: "清除画布",
    toggleGrid: "显示或隐藏网格",
    loadScene: "从文件加载",
    showFonts: "显示字体选择器",
    theme: "主题",
    link: { hint: "在此输入或粘贴链接", goToElement: "前往目标元素" },
    lineEditor: { editArrow: "编辑箭头" },
    followUs: "关注我们",
    discordChat: "Discord 聊天",
    zoomToFitViewport: "缩放以适应窗口",
    zoomToFitSelection: "缩放以适应选区",
    zoomToFit: "缩放以显示全部元素",
    installPWA: "安装到本机",
    autoResize: "启用文字自动调整大小",
    imageCropping: "裁剪图片",
    unCroppedDimension: "未裁剪尺寸",
    copyElementLink: "复制对象链接",
    linkToElement: "对象链接",
    wrapSelectionInFrame: "用画框包住选区",
    drawingCanvas: "绘制画布",
    prompt: "提示词",
    changeTextAlign: "更改文本对齐",
    changeVerticalAlign: "更改垂直对齐",
    changeEdgeRoundness: "更改边角圆度",
    changeArrowheads: "更改端点",
    goToCollaborator: "转到协作者",
    enterFullscreen: "进入全屏",
    embeddedContent: "Excalidraw 嵌入内容",
    excalidrawLinks: "Excalidraw 链接",
    aiBeta: "AI 测试版",
  },
  quickSearch: { placeholder: "快速查找" },
  search: {
    title: "在画布上查找",
    noMatch: "没有找到匹配项…",
    singleResult: "个结果",
    multipleResults: "个结果",
    placeholder: "查找画布上的文字…",
  },
  shareDialog: { or: "或" },
  stats: {
    shapes: "形状",
    fullTitle: "画布与形状属性",
    generalStats: "常规",
    elementProperties: "形状属性",
    canvasHeading: "画布",
    gridStep: "网格间距",
  },
  toast: {
    copyToClipboardAsSvg: "已将 {{exportSelection}} 作为 SVG 复制到剪贴板\n({{exportColorScheme}})",
    elementLinkCopied: "链接已复制到剪贴板",
    unrecognizedLinkFormat: "嵌入的链接不符合格式。请尝试粘贴源网站提供的“嵌入”字符串。",
  },
  userList: {
    empty: "没有找到用户",
    hint: {
      text: "点击用户以跟随",
      followStatus: "正在跟随此用户",
      inCall: "此用户正在语音通话",
      micMuted: "此用户已静音",
      isSpeaking: "此用户正在说话",
    },
  },
  mermaid: {
    placeholder: "在此编写 Mermaid 图表定义…",
    middleStep: "目前会先转成 Mermaid。描述流程图、工作流或类似图表时，效果最好。",
    generate: "生成",
    describe: "描述你想看到的内容…",
  },
}

const traditional: LocaleNode = {
  buttons: {
    copyLink: "複製連結",
    systemMode: "跟隨系統",
    clearReset: "重置畫布",
  },
  alerts: {
    clearReset: "這將會清除整個畫布。你確定嗎？",
    cannotExportEmptyCanvas: "無法輸出空白的畫布。",
    uploadedSecurly: "上傳已透過端到端加密，Excalidraw 伺服器和第三方都無法讀取其內容。",
  },
  commandPalette: {
    title: "命令面板",
    shortcuts: { select: "選取", confirm: "確認", close: "關閉" },
    recents: "最近使用",
    search: { placeholder: "搜尋選單和命令", noMatch: "沒有相符的命令…" },
    itemNotAvailable: "此命令無法使用…",
    shortcutHint: "開啟命令面板，請使用 {{shortcut}}",
  },
  element: {
    rectangle: "長方形",
    diamond: "菱形",
    ellipse: "橢圓",
    arrow: "箭頭",
    line: "線條",
    freedraw: "繪圖",
    text: "文字",
    image: "圖片",
    group: "群組",
    frame: "框架",
    magicframe: "線框稿轉為程式碼",
    embeddable: "嵌入網站",
    selection: "選取",
    iframe: "內嵌框架",
  },
  elementLink: {
    title: "連結到物件",
    desc: "點選畫布上的形狀，或貼上連結。",
    notFound: "在畫布上找不到連結的物件。",
  },
  errors: {
    saveLibraryError: "無法將資料庫儲存到儲存空間。請將資料庫儲存為本機檔案，以免遺失變更。",
    cannotResolveCollabServer: "無法連線至協作伺服器。請重新整理後再試一次。",
    brave_measure_text_error: {
      line1: "看起來您開啟了 Brave 瀏覽器的 <bold>積極封鎖指紋識別</bold> 設定。",
    },
  },
  fontList: {
    badge: { old: "舊版" },
    sceneFonts: "此檔案中的字型",
    availableFonts: "可用字型",
    empty: "沒有找到字型",
  },
  headings: { canvasActions: "畫布動作" },
  helpDialog: {
    createFlowchart: "從形狀建立流程圖",
    navigateFlowchart: "在流程圖中移動",
    cropStart: "裁剪圖片",
    cropFinish: "完成圖片裁剪",
  },
  hints: {
    dismissSearch: "按 Esc 關閉尋找",
    arrowTool: "點選繪製多點，拖曳繪製直線。再按 {{arrowShortcut}} 可切換箭頭類型。",
    createFlowchart: "按住 CtrlOrCmd 與方向鍵，從形狀建立流程圖",
    enterCropEditor: "按兩下圖片或按 Enter 進行裁剪",
    leaveCropEditor: "點選圖片外部，或按 Enter 或 Esc 完成裁剪",
  },
  labels: {
    changeStroke: "更改描邊顏色",
    changeBackground: "更改背景顏色",
    arrowhead_crowfoot_many: "烏鴉腳（多）",
    arrowhead_crowfoot_one: "烏鴉腳（一）",
    arrowhead_crowfoot_one_or_many: "烏鴉腳（一或多）",
    more_options: "更多選項",
    arrowtypes: "箭頭類型",
    arrowtype_sharp: "尖角箭頭",
    arrowtype_round: "曲線箭頭",
    arrowtype_elbowed: "肘形箭頭",
    clearCanvas: "清除畫布",
    toggleGrid: "顯示或隱藏網格",
    loadScene: "從檔案載入",
    showFonts: "顯示字型選擇器",
    theme: "主題",
    link: { hint: "在此輸入或貼上連結", goToElement: "前往目標元素" },
    lineEditor: { editArrow: "編輯箭頭" },
    followUs: "關注我們",
    discordChat: "Discord 聊天",
    zoomToFitViewport: "縮放以適應視窗",
    zoomToFitSelection: "縮放以適應選取範圍",
    zoomToFit: "縮放以顯示全部元素",
    installPWA: "安裝到本機",
    autoResize: "啟用文字自動調整大小",
    imageCropping: "裁剪圖片",
    unCroppedDimension: "未裁剪尺寸",
    copyElementLink: "複製物件連結",
    linkToElement: "物件連結",
    wrapSelectionInFrame: "用框架包住選取範圍",
    canvasBackground: "畫布背景",
    drawingCanvas: "繪圖畫布",
    changeTextAlign: "更改文字對齊",
    changeVerticalAlign: "更改垂直對齊",
    changeEdgeRoundness: "更改邊角圓度",
    changeArrowheads: "更改端點",
    goToCollaborator: "前往協作者",
    enterFullscreen: "進入全螢幕",
    embeddedContent: "Excalidraw 嵌入內容",
    excalidrawLinks: "Excalidraw 連結",
    aiBeta: "AI 測試版",
  },
  library: {
    hint_emptyLibrary: "選取畫布上的物件以加入，或從下方的公開資料庫安裝。",
  },
  errorSplash: {
    clearCanvasMessage: "若重新載入仍無法解決問題，嘗試<button>清除畫布。</button>",
  },
  encrypted: {
    tooltip: "你的作品已使用端到端加密，Excalidraw 的伺服器也無法取得其內容。",
  },
  roomDialog: {
    desc_privacy: "連線使用端到端加密，無須擔心作品的安全性。即使是我們的伺服器也無法取得其內容。",
  },
  publishDialog: {
    placeholder: {
      githubHandle: "GitHub 帳號（選填），填寫後您可編輯已送出待審查的資料庫",
    },
  },
  quickSearch: { placeholder: "快速尋找" },
  search: {
    title: "在畫布上尋找",
    noMatch: "沒有找到相符項目…",
    singleResult: "個結果",
    multipleResults: "個結果",
    placeholder: "尋找畫布上的文字…",
  },
  shareDialog: { or: "或" },
  stats: {
    shapes: "形狀",
    fullTitle: "畫布與形狀屬性",
    generalStats: "一般",
    elementProperties: "形狀屬性",
    canvasHeading: "畫布",
    gridStep: "網格間距",
  },
  toast: {
    copyToClipboardAsSvg: "以 SVG 格式將 {{exportSelection}} 複製至剪貼簿\n({{exportColorScheme}})",
    elementLinkCopied: "連結已複製到剪貼簿",
  },
  userList: {
    empty: "沒有找到使用者",
    hint: {
      text: "點選使用者以跟隨",
      followStatus: "正在跟隨此使用者",
      inCall: "此使用者正在語音通話",
      micMuted: "此使用者已靜音",
      isSpeaking: "此使用者正在說話",
    },
  },
  mermaid: {
    description:
      "目前僅支援<flowchartLink>流程圖</flowchartLink>、<sequenceLink>序列圖</sequenceLink>及<classLink>類別圖</classLink>。其餘類型在 Excalidraw 中將以圖像呈現。",
    placeholder: "在此編寫 Mermaid 圖表定義…",
    middleStep: "目前會先轉成 Mermaid。描述流程圖、工作流程或類似圖表時，效果最好。",
    generate: "產生",
    describe: "描述你想看到的內容…",
  },
}

const catalogs: Record<string, LocaleNode> = {
  en: english,
  "zh-CN": simplified,
  "zh-TW": traditional,
}

export function localeGap(lang: string): LocaleNode {
  return catalogs[lang] ?? {}
}

export function assignGap(target: { [key: string]: LocaleNode }, patch: LocaleNode) {
  if (typeof patch !== "object") return
  for (const [key, value] of Object.entries(patch)) {
    if (typeof value === "string") {
      target[key] = value
      continue
    }
    const current = target[key]
    if (typeof current !== "object" || current == null) target[key] = {}
    assignGap(target[key] as { [key: string]: LocaleNode }, value)
  }
}
