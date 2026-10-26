bool isVillageAssetPath(String path) =>
    !path.contains('..') &&
    (path.startsWith('/assets/village/') ||
        ((path.startsWith('/assets/models/') ||
                path.startsWith('/assets/backgrounds/3d/')) &&
            path.endsWith('.glb')));
