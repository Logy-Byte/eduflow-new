{{flutter_js}}
{{flutter_build_config}}
const bootStatus = window.eduflowBoot;
// The isolated private R28 QA route shares byte-identical Flutter engine
// resources from the previous build, avoiding duplicate 38 MB site assets.
// The normal app retains its standard local resource behavior.
const isPrivateQaStage = typeof document.baseURI === 'string' && ['/review-28-stage/app/', '/review-28-final/app/'].some(path => new URL(document.baseURI).pathname.startsWith(path));
const qaEngineConfig = isPrivateQaStage ? {canvasKitBaseUrl: '/review-25-release/app/canvaskit/'} : {};
try {
  Promise.resolve(_flutter.loader.load({
    config: qaEngineConfig,
    onEntrypointLoaded: async (initializer) => {
      try {
        bootStatus?.initializing();
        const app = await initializer.initializeEngine();
        await app.runApp();
        bootStatus?.complete();
      } catch (_) {
        bootStatus?.fail();
      }
    }
  })).catch(() => bootStatus?.fail());
} catch (_) {
  bootStatus?.fail();
}
