// Hand-off to Prusa: uploads the generated file to Prusa's import endpoint and opens
// EasyPrint (browser) or PrusaSlicer (desktop, via the prusaslicer:// URL handler).
// The endpoint is the one used by Ghost Studio (https://github.com/gzeus/3D-Ghost-Generator, MIT);
// it is not publicly documented by Prusa and may change.

const IMPORT_URL = "https://slicer.printables.com/import";
const MAX_BYTES = 100 * 1000 * 1000;

// PrusaSlicer is a desktop application; hide its button on phones and tablets
export function canOpenPrusaSlicer(nav = navigator) {
  return !/Android|iPhone|iPad|iPod/i.test(nav.userAgent) && !(/Macintosh/.test(nav.userAgent) && nav.maxTouchPoints > 1);
}

export function uploadToPrusa(file, { signal, onProgress = () => {}, sourceName, sourceUrl } = {}) {
  if (file.size > MAX_BYTES) return Promise.reject(new Error("Prusa accepts files up to 100 MB. Download the file instead."));
  return new Promise((resolve, reject) => {
    if (signal?.aborted) { reject(new DOMException("Cancelled", "AbortError")); return; }
    const xhr = new XMLHttpRequest();
    const abort = () => xhr.abort();
    const finish = (fn, value) => { signal?.removeEventListener("abort", abort); fn(value); };
    xhr.open("POST", IMPORT_URL);
    xhr.setRequestHeader("Accept", "application/json");
    xhr.timeout = 120000;
    xhr.upload.onprogress = (e) => { if (e.lengthComputable) onProgress((e.loaded / e.total) * 100); };
    xhr.onload = () => {
      try {
        const json = JSON.parse(xhr.responseText);
        if (xhr.status < 200 || xhr.status >= 300) {
          throw new Error(json.error === "file-too-large" ? "Prusa accepts files up to 100 MB." : `Upload to Prusa failed (${json.error || xhr.status}).`);
        }
        // Only accept the expected destinations
        const easyprint = new URL(json.easyprint_url), slicer = new URL(json.prusaslicer_url);
        const fileUrl = new URL(slicer.searchParams.get("file"));
        if (easyprint.origin !== "https://www.printables.com" || easyprint.pathname !== "/slice" ||
            slicer.protocol !== "prusaslicer:" || slicer.hostname !== "open" ||
            fileUrl.origin !== "https://slicer.printables.com" || !fileUrl.pathname.startsWith("/import/temp/")) {
          throw new Error("Prusa returned an unexpected destination.");
        }
        finish(resolve, json);
      } catch (e) { finish(reject, e); }
    };
    xhr.onerror = () => finish(reject, new Error("Could not reach Prusa. Check your connection and try again."));
    xhr.ontimeout = () => finish(reject, new Error("Upload to Prusa timed out."));
    xhr.onabort = () => finish(reject, new DOMException("Cancelled", "AbortError"));
    signal?.addEventListener("abort", abort, { once: true });
    const form = new FormData();
    form.append("file", file, file.name);
    if (sourceName) form.append("file_source_name", sourceName);
    if (sourceUrl) form.append("file_source_url", sourceUrl);
    xhr.send(form);
  });
}

// getFile: () => File | null (the file to upload); setStatus(text, isError)
export function setupPrusaButtons({ getFile, sourceName, setStatus }) {
  const $ = (id) => document.getElementById(id);
  const dialog = $("prusa-dialog"), progress = $("prusa-progress"), info = $("prusa-info"), link = $("prusa-continue"), close = $("prusa-close");
  let controller = null;
  $("prusaslicer").hidden = !canOpenPrusaSlicer();

  close.addEventListener("click", () => { if (controller) controller.abort(); else dialog.close(); });
  dialog.addEventListener("cancel", (e) => { if (controller) { e.preventDefault(); controller.abort(); } });

  for (const target of ["easyprint", "prusaslicer"]) {
    $(target).addEventListener("click", async () => {
      const file = getFile();
      if (!file || controller) return;
      controller = new AbortController();
      progress.value = 0;
      info.textContent = "Uploading to Prusa … 0 %";
      link.hidden = true;
      close.textContent = "Cancel";
      dialog.showModal();
      try {
        const json = await uploadToPrusa(file, {
          signal: controller.signal,
          sourceName,
          sourceUrl: /^https?:$/.test(location.protocol) ? location.origin + location.pathname : undefined,
          onProgress: (p) => {
            progress.value = p;
            info.textContent = p >= 100 ? "Preparing the model …" : `Uploading to Prusa … ${Math.round(p)} %`;
          },
        });
        progress.value = 100;
        const url = target === "easyprint" ? json.easyprint_url : json.prusaslicer_url;
        link.href = url;
        link.target = target === "easyprint" ? "_blank" : "_self";
        link.textContent = target === "easyprint" ? "Continue to EasyPrint ↗" : "Open PrusaSlicer";
        link.hidden = false;
        // Keep the link visible in case the browser blocks the automatic hand-off
        if (target === "easyprint") window.open(url, "_blank", "noopener,noreferrer");
        else link.click();
        info.textContent = "Model ready. If nothing opened, use the button below. The link expires after 30 minutes.";
        close.textContent = "Close";
        setStatus(target === "easyprint" ? "Sent to EasyPrint" : "Sent to PrusaSlicer");
      } catch (e) {
        dialog.close();
        if (e.name === "AbortError") setStatus("Upload to Prusa cancelled");
        else setStatus(e.message, true);
      } finally {
        controller = null;
      }
    });
  }
}
