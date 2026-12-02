import { spawn, spawnSync } from "node:child_process";
import { closeSync, openSync } from "node:fs";
import { mkdir, writeFile, readFile, access, copyFile } from "node:fs/promises";
import { join, resolve } from "node:path";
import { tmpdir } from "node:os";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

const requireFromUi = createRequire(new URL("../app/ui/package.json", import.meta.url));
const { Builder, By, Capabilities, until } = requireFromUi("selenium-webdriver");

const appImageInput = process.argv[2] ?? process.env.LOFILOOP_APPIMAGE;
if (!appImageInput) throw new Error("An AppImage path is required");
const appImage = resolve(appImageInput);
const fixtureDir = resolve(process.env.LOFILOOP_GUI_TEST_FIXTURES ?? process.env.LOFILOOP_TEST_FIXTURES ?? "");
const repoRoot = resolve(fileURLToPath(new URL("..", import.meta.url)));
const reportPath = process.env.LOFILOOP_E2E_REPORT ?? join(tmpdir(), "lofiloop-appimage-e2e.json");
if (process.env.LOFILOOP_LAUNCH_ONLY !== "1" && !process.env.LOFILOOP_TEST_FIXTURES) {
  throw new Error("LOFILOOP_TEST_FIXTURES is required for the desktop operation suite");
}

const tempRoot = join(tmpdir(), `lofiloop-appimage-e2e-${process.pid}`);
const artifactDir = resolve(process.env.LOFILOOP_E2E_ARTIFACT_DIR ?? tempRoot);
const configRoot = join(tempRoot, "xdg-config");
const dataRoot = join(tempRoot, "xdg-data");
const outputRoot = join(tempRoot, "outputs with spaces");
await mkdir(join(configRoot, "LofiLoop"), { recursive: true });
await mkdir(dataRoot, { recursive: true });
await mkdir(outputRoot, { recursive: true });
if (process.env.LOFILOOP_TEST_FIXTURES) {
  await copyFile(join(fixtureDir, "track 2.m4a"), join(outputRoot, "track 2.m4a"));
}
await mkdir(artifactDir, { recursive: true });
await writeFile(
  join(configRoot, "LofiLoop", "config.json"),
  JSON.stringify({
    ffmpeg_dir: null,
    duration_minutes: 60,
    video_loop_s: 3.5,
    video_xfade_s: 0.5,
    audio_xfade_s: 0.5,
    policy: "replace",
    encoder: "quality",
    bitrate_video: "500k",
    target_lufs: -14,
    output_dir: null,
    onboarded: true,
  }),
);

const env = {
  ...process.env,
  GDK_BACKEND: "x11",
  WEBKIT_DISABLE_DMABUF_RENDERER: "1",
  XDG_CONFIG_HOME: configRoot,
  XDG_DATA_HOME: dataRoot,
};
if ((process.env.LOFILOOP_APPIMAGE_MODE ?? "extract") === "extract") {
  env.APPIMAGE_EXTRACT_AND_RUN = "1";
} else {
  delete env.APPIMAGE_EXTRACT_AND_RUN;
}
const driverLog = join(tempRoot, "tauri-driver.log");
const driverLogFd = openSync(driverLog, "w");
let driverProc;
try {
  // Keep child output in a file instead of pipes. The relaunched GTK process can
  // inherit the driver's pipe descriptors and keep Node alive after the suite
  // has written its successful report.
  driverProc = spawn("tauri-driver", ["--port", "4444"], { env, stdio: ["ignore", driverLogFd, driverLogFd] });
} finally {
  closeSync(driverLogFd);
}

async function driverOutput() {
  try {
    return await readFile(driverLog, "utf8");
  } catch {
    return "";
  }
}

async function waitForDriver() {
  const deadline = Date.now() + 30_000;
  while (Date.now() < deadline) {
    if (driverProc.exitCode !== null) throw new Error(`tauri-driver exited: ${await driverOutput()}`);
    try {
      const response = await fetch("http://127.0.0.1:4444/status");
      if (response.ok) return;
    } catch {}
    await new Promise((resolve) => setTimeout(resolve, 250));
  }
  throw new Error(`tauri-driver did not become ready: ${await driverOutput()}`);
}

async function newSession() {
  const capabilities = new Capabilities();
  capabilities.setBrowserName("wry");
  capabilities.set("tauri:options", { application: appImage });
  return new Builder()
    .usingServer("http://127.0.0.1:4444")
    .withCapabilities(capabilities)
    .build();
}

async function invoke(driver, command, args = {}) {
  const result = await driver.executeAsyncScript((name, values, done) => {
    const api = window.__TAURI__?.core?.invoke;
    if (!api) return done({ ok: false, error: "Tauri IPC is unavailable" });
    api(name, values).then(
      (value) => done({ ok: true, value }),
      (error) => done({ ok: false, error: String(error) }),
    );
  }, command, args);
  if (!result.ok) throw new Error(`${command} failed: ${result.error}`);
  return result.value;
}

function withTimeout(promise, timeoutMs, label) {
  let timer;
  return Promise.race([
    promise,
    new Promise((_, reject) => {
      timer = setTimeout(() => reject(new Error(`${label} exceeded ${timeoutMs} ms`)), timeoutMs);
    }),
  ]).finally(() => clearTimeout(timer));
}

function xdo(...args) {
  phase(`xdotool ${args.join(" ")}`);
  const result = spawnSync("xdotool", args, { env, encoding: "utf8", timeout: 5_000 });
  if (result.status !== 0) {
    throw new Error(`xdotool ${args.join(" ")} failed: ${result.error?.message || result.stderr || result.stdout}`);
  }
  return result.stdout.trim();
}

function typePath(path) {
  phase("typing selected path into the GTK location field");
  xdo("key", "ctrl+a");
  xdo("type", "--clearmodifiers", "--delay", "10", path);
}

function captureDesktop(name) {
  const output = join(artifactDir, name);
  const result = spawnSync("scrot", [output], { env, encoding: "utf8", timeout: 5_000 });
  if (result.status !== 0) {
    phase(`desktop screenshot ${name} unavailable: ${result.error?.message || result.stderr || result.stdout}`);
  }
}

async function acceptNativePath(path, mainWindow, screenshotPrefix) {
  const selectingFolder = screenshotPrefix === "native-folder-dialog";
  phase(`native GTK dialog opened for ${screenshotPrefix}`);
  await new Promise((resolve) => setTimeout(resolve, 500));
  if (!selectingFolder) {
    xdo("key", "ctrl+l");
    await new Promise((resolve) => setTimeout(resolve, 200));
    typePath(path);
  }
  captureDesktop(`${screenshotPrefix}-before-accept.png`);
  if (!selectingFolder) {
    xdo("key", "Return");
    await new Promise((resolve) => setTimeout(resolve, 500));
  }
  captureDesktop(`${screenshotPrefix}-after-location-enter.png`);
  const focusedWindow = xdo("getwindowfocus");
  const focusedWindowName = xdo("getwindowname", focusedWindow);
  phase(`dialog returned; X11 focus is ${focusedWindow} (${focusedWindowName})`);
  if (focusedWindow === mainWindow) throw new Error("GTK chooser did not receive X11 focus");
  const geometry = Object.fromEntries(
    xdo("getwindowgeometry", "--shell", focusedWindow)
      .split(/\s+/)
      .filter((line) => line.includes("="))
      .map((line) => line.split("=")),
  );
  phase(`GTK dialog geometry ${JSON.stringify(geometry)}`);
  if (selectingFolder) {
    const folderX = Math.round(Number(geometry.X) + 350);
    const folderY = Math.round(Number(geometry.Y) + 17);
    phase(`selecting most recently used output folder row at ${folderX},${folderY}`);
    xdo("mousemove", String(folderX), String(folderY));
    await new Promise((resolve) => setTimeout(resolve, 50));
    xdo("click", "1");
    await new Promise((resolve) => setTimeout(resolve, 300));
    captureDesktop(`${screenshotPrefix}-target-selected.png`);
  }
  const actionX = Math.round(Number(geometry.X) + Number(geometry.WIDTH) - 55);
  const actionY = Math.round(Number(geometry.Y) + Number(geometry.HEIGHT) - 43);
  if (!Number.isFinite(actionX) || !Number.isFinite(actionY)) {
    throw new Error(`Could not determine GTK chooser action position: ${JSON.stringify(geometry)}`);
  }
  phase(`clicking GTK chooser confirmation button at ${actionX},${actionY}`);
  xdo("mousemove", String(actionX), String(actionY));
  await new Promise((resolve) => setTimeout(resolve, 50));
  xdo("click", "1");
  await new Promise((resolve) => setTimeout(resolve, 300));
  captureDesktop(`${screenshotPrefix}-after-accept.png`);
}

async function chooseNativePath(driver, selector, path, mainWindow) {
  phase(`clicking native picker ${selector}`);
  await withTimeout(driver.findElement(By.css(selector)).click(), 15_000, `click ${selector}`);
  await acceptNativePath(path, mainWindow, "native-file-dialog");
  const basename = path.split(/[\\/]/).pop();
  phase(`waiting for ${basename} to appear in the frontend`);
  const selectedInDom = () => driver.executeScript((testId, name) => {
    if (testId === "merge-add-files") {
      return Array.from(document.querySelectorAll(".tracklist .name"))
        .some((item) => item.textContent.trim() === name);
    }
    return document.querySelector(`[data-testid="${testId}"] .value`)?.textContent.trim() === name;
  }, selector.match(/data-testid="([^"]+)"/)?.[1], basename);
  await withTimeout(
    driver.wait(async () => Boolean(await selectedInDom()), 20_000),
    30_000,
    "selected path DOM update",
  );
  phase("native picker selection confirmed in the frontend");
}

function validateMedia(path, { duration, video = "required", audio = "optional" }) {
  const validator = join(repoRoot, "scripts", "verify_media_output.py");
  const result = spawnSync(
    "python3",
    [validator, path, "--duration", String(duration), "--tolerance", "0.8", "--video", video, "--audio", audio, "--aspect-ratio", "4/3", "--decode"],
    { env, encoding: "utf8" },
  );
  if (result.status !== 0) throw new Error(`published AppImage output failed validation: ${result.stderr || result.stdout}`);
  return JSON.parse(result.stdout);
}

const results = {
  appimage: appImage,
  appimage_launch_mode: "extract-and-run (GitHub Actions GUI runner)",
  frontend_loaded: false,
  ipc: {},
  media: [],
  cancellation: {},
  relaunch: false,
};
let rssInterval;
let peakRssKiB = 0;

function sampleAppRss() {
  const processes = spawnSync("ps", ["-eo", "rss=,args="], { encoding: "utf8" });
  for (const line of (processes.stdout ?? "").split("\n")) {
    if (!line.includes("lofiloop-app") || line.includes("linux-appimage-e2e.mjs")) continue;
    const rss = Number(line.trim().split(/\s+/, 1)[0]);
    if (Number.isFinite(rss)) peakRssKiB = Math.max(peakRssKiB, rss);
  }
}

let driver;
function phase(message) {
  console.log(`[appimage-e2e] ${new Date().toISOString()} ${message}`);
}

try {
  phase("waiting for tauri-driver");
  await waitForDriver();
  const startupStarted = Date.now();
  phase("starting packaged application session");
  driver = await newSession();
  await driver.manage().setTimeouts({ script: 180_000, pageLoad: 30_000, implicit: 0 });
  await driver.wait(until.elementLocated(By.css('[data-testid="tab-loop"]')), 45_000);
  results.startup_seconds = (Date.now() - startupStarted) / 1000;
  rssInterval = setInterval(sampleAppRss, 500);
  results.frontend_loaded = true;
  results.window_title = await driver.getTitle();
  await driver.takeScreenshot().then((shot) => writeFile(join(artifactDir, "desktop-start.png"), Buffer.from(shot, "base64")));
  phase("frontend loaded; checking packaged IPC and multimedia engine");

  results.ipc.platform = await invoke(driver, "app_platform");
  if (results.ipc.platform !== "linux") throw new Error(`expected Linux platform, got ${results.ipc.platform}`);
  results.ipc.engine = await invoke(driver, "check_engine");
  if (!results.ipc.engine.ok) throw new Error(`bundled multimedia engine not ready: ${results.ipc.engine.detail}`);

  if (process.env.LOFILOOP_LAUNCH_ONLY === "1") {
    results.native_fuse_launch_smoke = true;
  } else {
  // Query X11 input focus directly. Xvfb runners do not necessarily start a
  // window manager, so the EWMH-based getactivewindow command is unavailable.
  const mainWindow = xdo("getwindowfocus");
  phase("selecting video through the native GTK file dialog");
  await chooseNativePath(driver, '[data-testid="video-picker"]', join(fixtureDir, "video with audio.mp4"), mainWindow);
  await driver.wait(() => driver.executeScript(() =>
    document.querySelector('[data-testid="video-picker"] .meta')?.textContent.includes("320×240") ?? false,
  ), 20_000);
  phase("selecting replacement audio through the native GTK file dialog");
  await chooseNativePath(driver, '[data-testid="audio-picker"]', join(fixtureDir, "track 1.wav"), mainWindow);
  results.native_file_dialogs = { video: true, replacement_audio: true, metadata_probe: true };
  results.ipc.probe = await invoke(driver, "describe", { path: join(fixtureDir, "video with audio.mp4") });
  if (!results.ipc.probe.has_audio || results.ipc.probe.duration_s < 5) throw new Error("FFprobe did not read the packaged test video");

  await driver.executeAsyncScript((done) => {
    window.__lofiloopProgress = [];
    window.__TAURI__.event.listen("progress", (event) => window.__lofiloopProgress.push(event.payload))
      .then((unlisten) => { window.__lofiloopUnlisten = unlisten; done(true); }, () => done(false));
  });
  const renderOutput = join(outputRoot, "desktop loop result.mp4");
  const renderOptions = {
    video: join(fixtureDir, "video with audio.mp4"),
    audio: join(fixtureDir, "track 1.wav"),
    output: renderOutput,
    duration_s: 17.3,
    video_loop_s: 3.5,
    audio_fade_out_s: 1,
    video_xfade_s: 0.5,
    audio_xfade_s: 0.5,
    policy: "replace",
    encoder: "quality",
    bitrate_video: "500k",
    bitrate_audio: "128k",
    target_lufs: -14,
    silence_dbfs: -50,
    target: { height: null, fps: null },
  };
  phase("starting packaged desktop video render");
  const render = await invoke(driver, "render", { opts: renderOptions });
  phase("desktop video render returned; validating output");
  const progressEvents = await driver.executeScript("return window.__lofiloopProgress || []");
  if (!progressEvents.length) throw new Error("packaged desktop emitted no progress events during rendering");
  results.progress_event_count = progressEvents.length;
  const renderValidation = validateMedia(renderOutput, { duration: 17.3, video: "required", audio: "required" });
  results.media.push({ operation: "desktop video render", report: render, validation: renderValidation });

  await driver.findElement(By.css('[data-testid="tab-merge"]')).click();
  await driver.wait(until.elementLocated(By.css('[data-testid="merge-add-files"]')), 10_000);
  results.merge_page_loaded = true;
  const mergeWindow = xdo("getwindowfocus");
  phase("selecting merge tracks through native GTK file dialogs");
  await chooseNativePath(driver, '[data-testid="merge-add-files"]', join(fixtureDir, "track 1.wav"), mergeWindow);
  await chooseNativePath(driver, '[data-testid="merge-add-files"]', join(outputRoot, "track 2.m4a"), mergeWindow);
  const mergeTrackList = await driver.executeScript(
    "return Array.from(document.querySelectorAll('.tracklist .name')).map((item) => item.textContent.trim())",
  );
  if (mergeTrackList.indexOf("track 1.wav") < 0 || mergeTrackList.indexOf("track 2.m4a") < mergeTrackList.indexOf("track 1.wav")) {
    throw new Error("desktop merge UI did not preserve selected track order");
  }
  await driver.findElement(By.css('[data-testid="merge-start"]')).click();
  await acceptNativePath(outputRoot, mergeWindow, "native-folder-dialog");
  const mergeOutput = join(outputRoot, "gabungan_2_lagu.m4a");
  phase("waiting for packaged desktop audio merge output");
  await driver.wait(async () => {
    try {
      await access(mergeOutput);
      return (await driver.executeScript(
        "return Array.from(document.querySelectorAll('.summary')).some((item) => item.innerText.includes('Waktu proses'))",
      ));
    } catch {
      return false;
    }
  }, 120_000);
  const mergeUi = await driver.executeScript(
    "return Array.from(document.querySelectorAll('.summary')).map((item) => item.innerText).find((text) => text.includes('Waktu proses')) || ''",
  );
  if (!mergeUi.includes("48000 Hz · 2 kanal")) throw new Error("desktop merge UI reported an unexpected output format");
  const mergeValidation = validateMedia(mergeOutput, { duration: 8, video: "absent", audio: "required" });
  results.media.push({ operation: "desktop audio merge from UI", validation: mergeValidation });
  results.native_file_dialogs.merge_folder = true;
  results.merge_ui_report = mergeUi.slice(-2000);
  phase("desktop audio merge returned; validating output");

  const invalidOutput = join(outputRoot, "failed render.mp4");
  phase("checking invalid-input error and recovery");
  const failed = await driver.executeAsyncScript((opts, done) => {
    window.__TAURI__.core.invoke("render", { opts }).then(
      (value) => done({ ok: true, value }),
      (error) => done({ ok: false, error: String(error) }),
    );
  }, { ...renderOptions, video: join(fixtureDir, "missing fixture.mp4"), output: invalidOutput });
  if (failed.ok) throw new Error("invalid media unexpectedly rendered successfully");
  results.failed_render = failed.error;
  results.job_idle_after_failure = !(await invoke(driver, "job_state"));
  if (!results.job_idle_after_failure) throw new Error("failed rendering left the job lock set");

  const cancelOutput = join(outputRoot, "cancelled long render.mp4");
  phase("starting long render for cancellation test");
  const cancelStart = await driver.executeScript((opts) => {
    window.__lofiloopCancelResult = null;
    window.__lofiloopCancelPromise = window.__TAURI__.core.invoke("render", { opts }).then(
      (value) => { window.__lofiloopCancelResult = { ok: true, value }; },
      (error) => { window.__lofiloopCancelResult = { ok: false, error: String(error) }; },
    );
    return true;
  }, {
    ...renderOptions,
    video: join(fixtureDir, "video with audio.mp4"),
    audio: null,
    output: cancelOutput,
    duration_s: 1800,
    video_loop_s: 5,
    video_xfade_s: 1,
    target: { height: 1080, fps: 60 },
  });
  if (!cancelStart) throw new Error("render cancellation test did not start");
  let buildingUnit = false;
  const cancelDeadline = Date.now() + 30_000;
  while (Date.now() < cancelDeadline) {
    buildingUnit = await driver.executeScript(
      "return (window.__lofiloopProgress || []).some((event) => String(event.message || '').includes('membangun unit video'))",
    );
    if (buildingUnit) break;
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  if (!buildingUnit) throw new Error("render never reached FFmpeg unit construction for cancellation test");
  phase("requesting render cancellation");
  await new Promise((resolve) => setTimeout(resolve, 250));
  await invoke(driver, "cancel_job");
  let cancelResult;
  const resultDeadline = Date.now() + 60_000;
  while (Date.now() < resultDeadline) {
    cancelResult = await driver.executeScript("return window.__lofiloopCancelResult");
    if (cancelResult) break;
    await new Promise((resolve) => setTimeout(resolve, 250));
  }
  if (!cancelResult || cancelResult.ok) throw new Error(`render did not report cancellation: ${JSON.stringify(cancelResult)}`);
  results.cancellation = { active_ffmpeg_cancelled: true, error: cancelResult.error };
  results.job_idle_after_cancel = !(await invoke(driver, "job_state"));
  if (!results.job_idle_after_cancel) throw new Error("cancelled rendering left the job lock set");
  try {
    await access(cancelOutput);
    throw new Error("cancelled render left a partial final output");
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
  }
  results.cancellation.partial_output_removed = true;
  phase("cancellation passed; capturing the desktop before relaunch");
  captureDesktop("desktop-after-operations.png");
  phase("post-operation desktop screenshot captured");

  phase("closing the packaged application WebDriver session");
  await withTimeout(driver.quit(), 10_000, "first desktop session shutdown");
  driver = null;
  phase("starting a fresh packaged application WebDriver session");
  driver = await withTimeout(newSession(), 60_000, "desktop relaunch session startup");
  phase("waiting for the relaunched frontend");
  await withTimeout(
    driver.manage().setTimeouts({ script: 180_000, pageLoad: 30_000, implicit: 0 }),
    10_000,
    "relaunch WebDriver timeout configuration",
  );
  await withTimeout(
    driver.wait(until.elementLocated(By.css('[data-testid="tab-loop"]')), 45_000),
    50_000,
    "relaunched frontend readiness",
  );
  results.relaunch = true;
  phase("packaged desktop E2E completed successfully");
  }
} finally {
  if (rssInterval) clearInterval(rssInterval);
  sampleAppRss();
  results.peak_app_rss_kib = peakRssKiB || null;
  if (driver) await withTimeout(driver.quit().catch(() => {}), 10_000, "WebDriver session shutdown").catch((error) => phase(error.message));
  if (driverProc.exitCode === null && driverProc.signalCode === null) {
    const gracefulExit = new Promise((resolve) => {
      const onExit = () => {
        clearTimeout(timer);
        resolve(true);
      };
      const timer = setTimeout(() => {
        driverProc.removeListener("exit", onExit);
        resolve(false);
      }, 2_000);
      driverProc.once("exit", onExit);
      driverProc.kill("SIGTERM");
    });
    if (!(await gracefulExit) && driverProc.exitCode === null && driverProc.signalCode === null) {
      const forcedExit = new Promise((resolve) => {
        const onExit = () => {
          clearTimeout(timer);
          resolve(true);
        };
        const timer = setTimeout(() => {
          driverProc.removeListener("exit", onExit);
          resolve(false);
        }, 2_000);
        driverProc.once("exit", onExit);
        driverProc.kill("SIGKILL");
      });
      if (!(await forcedExit)) phase("tauri-driver did not report exit after SIGKILL");
    }
  }
  await copyFile(driverLog, join(artifactDir, "tauri-driver.log")).catch(() => {});
  await writeFile(reportPath, JSON.stringify(results, null, 2) + "\n");
}

console.log(JSON.stringify(results, null, 2));
