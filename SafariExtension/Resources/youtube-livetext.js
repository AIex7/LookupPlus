(() => {
  const PAUSED_CLASS = "yt-livetext-paused";
  const DRAG_THRESHOLD_PX = 4;

  let attachedPlayer = null;
  let attachedVideo = null;
  let dragStart = null;
  let suppressNextClick = false;

  function updatePausedState() {
    if (!attachedPlayer || !attachedVideo) return;
    if (attachedVideo.paused && !attachedVideo.ended) {
      attachedPlayer.classList.add(PAUSED_CLASS);
    } else {
      attachedPlayer.classList.remove(PAUSED_CLASS);
    }
  }

  function isPausedVideoTarget(target) {
    return (
      attachedVideo &&
      attachedVideo.paused &&
      !attachedVideo.ended &&
      (target === attachedVideo || target instanceof HTMLVideoElement)
    );
  }

  // Stop YouTube's listeners at window capture phase without calling preventDefault(),
  // so Safari's native Live Text on <video> still receives mouse/right-click events.
  for (const eventName of ["pointerdown", "mousedown", "pointerup", "mouseup"]) {
    window.addEventListener(
      eventName,
      (e) => {
        if (!isPausedVideoTarget(e.target)) return;

        if (eventName === "mousedown" && e.button === 0) {
          dragStart = { x: e.clientX, y: e.clientY };
          suppressNextClick = false;
        }

        e.stopPropagation();
      },
      true
    );
  }

  window.addEventListener(
    "mousemove",
    (e) => {
      if (!dragStart) return;
      const dx = e.clientX - dragStart.x;
      const dy = e.clientY - dragStart.y;
      if (Math.hypot(dx, dy) > DRAG_THRESHOLD_PX) {
        suppressNextClick = true;
      }
    },
    true
  );

  window.addEventListener(
    "click",
    (e) => {
      if (suppressNextClick && isPausedVideoTarget(e.target)) {
        e.stopPropagation();
        e.preventDefault();
      }
      dragStart = null;
      suppressNextClick = false;
    },
    true
  );

  window.addEventListener(
    "contextmenu",
    (e) => {
      if (isPausedVideoTarget(e.target)) {
        e.stopPropagation();
      }
    },
    true
  );

  function attachToPlayer() {
    const player = document.querySelector(".html5-video-player");
    const video = player?.querySelector("video.html5-main-video");
    if (!player || !video) return;
    if (player === attachedPlayer && video === attachedVideo) return;

    attachedPlayer = player;
    attachedVideo = video;

    video.addEventListener("pause", updatePausedState);
    video.addEventListener("play", updatePausedState);
    video.addEventListener("playing", updatePausedState);
    video.addEventListener("ended", updatePausedState);
    updatePausedState();
  }

  const observer = new MutationObserver(() => {
    attachToPlayer();
  });

  observer.observe(document.documentElement, {
    childList: true,
    subtree: true,
  });

  window.addEventListener("yt-navigate-finish", attachToPlayer);
  attachToPlayer();
})();
