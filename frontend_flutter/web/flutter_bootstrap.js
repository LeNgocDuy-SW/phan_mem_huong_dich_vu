{{flutter_js}}
{{flutter_build_config}}

// A distinct URL keeps older Flutter service-worker caches from serving the previous UI.
for (const build of _flutter.buildConfig.builds) {
  if (build.mainJsPath) build.mainJsPath += '?build=tables-20261126';
}
_flutter.loader.load({
  config: { canvasKitBaseUrl: 'canvaskit/' },
  onEntrypointLoaded: async function (engineInitializer) {
    try {
      const appRunner = await engineInitializer.initializeEngine();
      await appRunner.runApp();
      document.getElementById('startup')?.remove();
    } catch (error) {
      const message = document.getElementById('startup-message');
      if (message) message.textContent = 'Chưa mở được ứng dụng. Hãy tải lại trang để thử lại.';
      console.error('Bep Nha startup failed', error);
    }
  }
});
