(() => {
  const MAX_CHARS = 10;
  const HIGHLIGHT_NAME = "spacelookup-hit";
  const STYLE_ID = "spacelookup-highlight-style";
  const MEDIA_TAGS = new Set(["IMG", "VIDEO", "CANVAS", "PICTURE", "OBJECT", "EMBED"]);
  const BLOCK_TAGS = new Set([
    "ADDRESS", "ARTICLE", "ASIDE", "BLOCKQUOTE", "BR", "DD", "DETAILS",
    "DIALOG", "DIV", "DL", "DT", "FIELDSET", "FIGCAPTION", "FIGURE",
    "FOOTER", "FORM", "H1", "H2", "H3", "H4", "H5", "H6", "HEADER",
    "HGROUP", "HR", "LI", "MAIN", "NAV", "OL", "P", "PRE", "SECTION",
    "TABLE", "TBODY", "TD", "TFOOT", "TH", "THEAD", "TR", "UL"
  ]);

  let lastMouseX = 0;
  let lastMouseY = 0;
  let hasMouseInFrame = false;

  function ensureHighlightStyle() {
    if (document.getElementById(STYLE_ID)) return;
    const style = document.createElement("style");
    style.id = STYLE_ID;
    style.textContent = `
      ::highlight(${HIGHLIGHT_NAME}) {
        background-color: #d6c2ef;
        color: #000000;
      }
    `;
    (document.head || document.documentElement).appendChild(style);
  }

  function clearHighlight() {
    if (typeof CSS !== "undefined" && CSS.highlights) {
      CSS.highlights.delete(HIGHLIGHT_NAME);
    }
  }

  function applyHighlight(charPositions, matchedLength) {
    clearHighlight();
    if (
      matchedLength <= 0 ||
      !charPositions ||
      charPositions.length === 0 ||
      typeof CSS === "undefined" ||
      !CSS.highlights ||
      typeof Highlight === "undefined"
    ) {
      return;
    }

    ensureHighlightStyle();

    const count = Math.min(matchedLength, charPositions.length);
    const ranges = [];
    let currentNode = null;
    let rangeStart = 0;
    let rangeEnd = 0;

    for (let i = 0; i < count; i++) {
      const pos = charPositions[i];
      if (pos.node === currentNode && pos.start === rangeEnd) {
        rangeEnd = pos.end;
      } else {
        if (currentNode) {
          const r = document.createRange();
          r.setStart(currentNode, rangeStart);
          r.setEnd(currentNode, rangeEnd);
          ranges.push(r);
        }
        currentNode = pos.node;
        rangeStart = pos.start;
        rangeEnd = pos.end;
      }
    }

    if (currentNode) {
      const r = document.createRange();
      r.setStart(currentNode, rangeStart);
      r.setEnd(currentNode, rangeEnd);
      ranges.push(r);
    }

    if (ranges.length > 0) {
      CSS.highlights.set(HIGHLIGHT_NAME, new Highlight(...ranges));
    }
  }

  window.addEventListener(
    "mousemove",
    (e) => {
      lastMouseX = e.clientX;
      lastMouseY = e.clientY;
      hasMouseInFrame = true;
    },
    { capture: true, passive: true }
  );

  document.documentElement.addEventListener(
    "mouseleave",
    () => {
      hasMouseInFrame = false;
    },
    { passive: true }
  );

  window.addEventListener("mousedown", clearHighlight, { capture: true, passive: true });
  window.addEventListener("scroll", clearHighlight, { capture: true, passive: true });
  window.addEventListener("blur", clearHighlight, { passive: true });

  function rectContainsPoint(rect, x, y, padX = 2, padY = 4) {
    if (!rect || (rect.width === 0 && rect.height === 0)) return false;
    return (
      x >= rect.left - padX &&
      x <= rect.right + padX &&
      y >= rect.top - padY &&
      y <= rect.bottom + padY
    );
  }

  function getCharRect(textNode, offset) {
    if (offset < 0 || offset >= textNode.data.length) return null;
    const range = document.createRange();
    range.setStart(textNode, offset);
    range.setEnd(textNode, offset + 1);
    return range.getBoundingClientRect();
  }

  function isInsideRubyAnnotation(node) {
    let el = node.nodeType === Node.TEXT_NODE ? node.parentElement : node;
    while (el) {
      if (el.tagName === "RT" || el.tagName === "RP") return true;
      el = el.parentElement;
    }
    return false;
  }

  function nearestBlockAncestor(node) {
    let el = node.nodeType === Node.TEXT_NODE ? node.parentElement : node;
    while (el && el !== document.body) {
      if (BLOCK_TAGS.has(el.tagName)) return el;
      const display = window.getComputedStyle(el).display;
      if (
        display === "block" ||
        display === "table-cell" ||
        display === "list-item" ||
        display === "flex" ||
        display === "grid"
      ) {
        return el;
      }
      el = el.parentElement;
    }
    return document.body;
  }

  function isMediaElementUnderCursor(x, y) {
    const topEl = document.elementFromPoint(x, y);
    if (!topEl) return true;
    if (MEDIA_TAGS.has(topEl.tagName)) return true;
    if (topEl.closest("video, picture")) return true;
    return false;
  }

  /**
   * Intelligently locates the exact character under (x, y) using caretRangeFromPoint
   * plus per-character bounding-box verification, then collects up to MAX_CHARS
   * characters forward across inline text nodes within the same block along with
   * their exact DOM positions for CSS.highlights.
   */
  function extractTextAtPoint(x, y) {
    if (isMediaElementUnderCursor(x, y)) {
      return null;
    }

    if (typeof document.caretRangeFromPoint !== "function") {
      return null;
    }

    const caretRange = document.caretRangeFromPoint(x, y);
    if (!caretRange || caretRange.startContainer.nodeType !== Node.TEXT_NODE) {
      return null;
    }

    const startNode = caretRange.startContainer;
    const rawOffset = caretRange.startOffset;
    const len = startNode.data.length;
    if (len === 0) return null;

    let charOffset = -1;
    const rectAtOffset = getCharRect(startNode, rawOffset);
    const rectBefore = getCharRect(startNode, rawOffset - 1);

    if (rectContainsPoint(rectAtOffset, x, y)) {
      charOffset = rawOffset;
    } else if (rectContainsPoint(rectBefore, x, y)) {
      charOffset = rawOffset - 1;
    } else if (rectContainsPoint(rectAtOffset, x, y, 8, 8)) {
      charOffset = rawOffset;
    } else if (rectContainsPoint(rectBefore, x, y, 8, 8)) {
      charOffset = rawOffset - 1;
    } else {
      return null;
    }

    const startedInRubyRt = isInsideRubyAnnotation(startNode);
    const blockRoot = nearestBlockAncestor(startNode);

    let collected = "";
    const charPositions = [];

    const pushCharsFromNode = (node, startIdx) => {
      let utf16Pos = startIdx;
      const slice = node.data.slice(startIdx);
      for (const ch of slice) {
        if (ch === "\n" || ch === "\r") return true;
        const nextUtf16Pos = utf16Pos + ch.length;
        collected += ch;
        charPositions.push({ node, start: utf16Pos, end: nextUtf16Pos });
        utf16Pos = nextUtf16Pos;
        if (charPositions.length >= MAX_CHARS) return true;
      }
      return false;
    };

    if (!pushCharsFromNode(startNode, charOffset)) {
      const walker = document.createTreeWalker(blockRoot, NodeFilter.SHOW_TEXT);
      walker.currentNode = startNode;

      while (charPositions.length < MAX_CHARS) {
        const nextNode = walker.nextNode();
        if (!nextNode) break;
        if (!startedInRubyRt && isInsideRubyAnnotation(nextNode)) continue;
        if (nearestBlockAncestor(nextNode) !== blockRoot) break;
        if (pushCharsFromNode(nextNode, 0)) break;
      }
    }

    if (!collected.trim()) return null;

    // Measure the character's vertical bounds (including any enclosing <ruby> furigana)
    // relative to the mouse cursor so the native Dictionary popover never overlaps the text.
    const anchorCharRect = getCharRect(charPositions[0].node, charPositions[0].start);
    let topEdge = anchorCharRect ? anchorCharRect.top : y;
    let bottomEdge = anchorCharRect ? anchorCharRect.bottom : y;

    const rubyEl =
      charPositions[0].node.parentElement &&
      charPositions[0].node.parentElement.closest("ruby");
    if (rubyEl) {
      const rubyRect = rubyEl.getBoundingClientRect();
      if (rubyRect.height > 0 && rubyRect.height < 120) {
        topEdge = Math.min(topEdge, rubyRect.top);
        bottomEdge = Math.max(bottomEdge, rubyRect.bottom);
      }
    }

    const distAbove = Math.max(0, Math.min(80, Math.round(y - topEdge)));
    const distBelow = Math.max(0, Math.min(80, Math.round(bottomEdge - y)));

    return { text: collected, charPositions, distAbove, distBelow };
  }

  window.addEventListener(
    "keydown",
    (e) => {
      if (e.key === "Escape") {
        clearHighlight();
        return;
      }

      if (e.key !== "F19") return;
      if (!hasMouseInFrame) return;

      e.preventDefault();
      e.stopPropagation();
      clearHighlight();

      const extracted = extractTextAtPoint(lastMouseX, lastMouseY);
      const payload = extracted
        ? {
            action: "lookupText",
            text: extracted.text,
            distAbove: extracted.distAbove,
            distBelow: extracted.distBelow
          }
        : { action: "cmdCtrlD" };

      browser.runtime
        .sendMessage(payload)
        .then((response) => {
          if (extracted && response && typeof response.matchedLength === "number" && response.matchedLength > 0) {
            applyHighlight(extracted.charPositions, response.matchedLength);
          }
        })
        .catch(() => {});
    },
    { capture: true }
  );
})();
