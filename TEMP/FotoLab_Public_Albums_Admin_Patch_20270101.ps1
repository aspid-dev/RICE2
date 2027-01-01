$ErrorActionPreference = "Stop"
$root = "C:\Users\Admin\Desktop\RICE\fotolab"
Set-Location -LiteralPath $root
$sourcePath = Join-Path $root "src\AdminCms.tsx"
if (-not (Test-Path (Join-Path $root "package.json"))) { throw "FotoLab package.json not found." }
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$backup = "$sourcePath.pre-public-albums-$stamp.bak"
Copy-Item $sourcePath $backup -Force
$utf8 = New-Object System.Text.UTF8Encoding($false)
$nl = [Environment]::NewLine
$text = [IO.File]::ReadAllText($sourcePath, [Text.Encoding]::UTF8)

if (-not $text.Contains("async function refreshCatalogs()") -or -not $text.Contains("<h2>Каталоги</h2>")) { throw "Expected source anchors not found." }

if (-not $text.Contains("type PublicAlbum =")) {
  $anchor = "export default function AdminCms() {"
  if (([regex]::Matches($text,[regex]::Escape($anchor))).Count -ne 1) { throw "PublicAlbum type anchor ambiguous." }
  $text = $text.Replace($anchor, "type PublicAlbum = { path: string; title: string; count: number };" + $nl + $nl + $anchor)
}
$stateAnchor = '  const [catalogError, setCatalogError] = useState("");'
if (-not $text.Contains("const [publicAlbums, setPublicAlbums]")) {
  if (([regex]::Matches($text,[regex]::Escape($stateAnchor))).Count -ne 1) { throw "Public albums state anchor ambiguous." }
  $state = @'
  const [catalogError, setCatalogError] = useState("");
  const [catalogWarning, setCatalogWarning] = useState("");
  const [catalogUpdatedAt, setCatalogUpdatedAt] = useState<string | null>(null);
  const [publicAlbums, setPublicAlbums] = useState<PublicAlbum[]>([]);
'@
  $text = $text.Replace($stateAnchor, $state.TrimEnd())
}

$handlerPattern = '(?s)  async function refreshCatalogs\(\) \{.*?\r?\n  \}\r?\n(?=  async function deletePhoto)'
if ([regex]::Matches($text,$handlerPattern).Count -ne 1) { throw "refreshCatalogs handler anchor ambiguous." }
$handler = @'
  async function refreshCatalogs() {
    if (!isAdmin || catalogsRefreshing) return;
    setCatalogsRefreshing(true);
    setCatalogError("");
    setCatalogWarning("");
    try {
      // Same rules as App.tsx: unique public thumb paths in Tigris, grouped by first folder; hover is ignored.
      const response = await fetch("/api/gallery/previews", { cache: "no-store" });
      const payload = await response.json().catch(() => ({})) as {
        ok?: boolean; error?: string; previews?: Array<{ path?: unknown }>;
      };
      if (!response.ok || payload.ok !== true || !Array.isArray(payload.previews)) {
        throw new Error(payload.error || "Не удалось получить публичный каталог превью.");
      }
      const photoPaths = new Set<string>();
      for (const entry of payload.previews) {
        if (typeof entry.path !== "string") continue;
        let relativePath = entry.path;
        if (relativePath.startsWith("hover/")) continue;
        if (relativePath.startsWith("thumb/")) relativePath = relativePath.slice(6);
        if (!relativePath.toLowerCase().endsWith(".webp")) continue;
        const photoPath = relativePath.slice(0, -5);
        if (!photoPath || photoPath.split("/").some(part => !part || part === "." || part === "..")) continue;
        photoPaths.add(photoPath);
      }
      const groupCounts = new Map<string, number>();
      for (const photoPath of photoPaths) {
        const slash = photoPath.indexOf("/");
        const path = slash < 0 ? "" : photoPath.slice(0, slash);
        groupCounts.set(path, (groupCounts.get(path) || 0) + 1);
      }
      const albums = Array.from(groupCounts.entries()).map(([path, count]) => ({
        path, title: path ? path.split("/").pop() ?? path : "Корень", count
      })).sort((a, b) => a.title.localeCompare(b.title, "ru"));
      setPublicAlbums(albums);
      setCatalogUpdatedAt(new Date().toISOString());
      if (payload.previews.length >= 1000) {
        setCatalogWarning("API вернул 1000 объектов — достигнут предел выдачи. Полнота списка не подтверждена.");
      }
    } catch (e) {
      setCatalogError(e instanceof Error ? e.message : "Не удалось обновить публичные альбомы.");
    } finally {
      setCatalogsRefreshing(false);
    }
  }
'@
$text = [regex]::Replace($text,$handlerPattern,[System.Text.RegularExpressions.MatchEvaluator]{ param($m) $handler + $nl },1)

$effectAnchor = '  useEffect(() => { if (isAdmin) void refresh(); }, [isAdmin]);'
if (-not $text.Contains("void refreshCatalogs(); }, [isAdmin]")) {
  if (([regex]::Matches($text,[regex]::Escape($effectAnchor))).Count -ne 1) { throw "Initial catalogue load anchor ambiguous." }
  $text = $text.Replace($effectAnchor, $effectAnchor + $nl + '  useEffect(() => { if (isAdmin) void refreshCatalogs(); }, [isAdmin]);')
}

$uploadAnchor = '<label>Каталог назначения<select value={album} onChange={e => setAlbum(e.target.value)}><option value="">Корень Originals</option>{listing.folders.map(folder => <option key={folder} value={folder}>{folder}</option>)}</select></label>'
if (([regex]::Matches($text,[regex]::Escape($uploadAnchor))).Count -ne 1) { throw "MEGA upload selector anchor ambiguous." }
$uploadAddition = @'
<label>Каталог назначения<select value={album} onChange={e => setAlbum(e.target.value)}><option value="">Корень Originals</option>{listing.folders.map(folder => <option key={folder} value={folder}>{folder}</option>)}</select></label>
          <div className="cms-inline"><input value={newFolder} onChange={e => setNewFolder(e.target.value)} placeholder="Имя папки в MEGA"/><button className="cms-primary" disabled={busy} onClick={() => void createFolder()}><FolderPlus size={16}/> Создать папку</button></div>
          <small className="cms-hint">Это папка архива MEGA, а не публичный альбом. Альбом появится на сайте после появления фотографий и thumb-превью в Tigris.</small>
'@
$uploadAddition = $uploadAddition.TrimEnd()
$text = $text.Replace($uploadAnchor,$uploadAddition)

$oldCatalog = @(
'        <div className="cms-section-card">',
'          <h2>Каталоги</h2>',
'          <div className="cms-inline"><input value={newFolder} onChange={e => setNewFolder(e.target.value)} placeholder="Название нового каталога"/><button className="cms-primary" disabled={busy} onClick={() => void createFolder()}><FolderPlus size={16}/> Создать</button><button className="cms-secondary" disabled={busy || catalogsRefreshing} onClick={() => void refreshCatalogs()}><RefreshCw size={16}/> {catalogsRefreshing ? "Обновление…" : "Обновить"}</button></div>',
'          <p>Каталогов: {listing.folders.length}</p>',
'          {catalogError && <p className="cms-error" role="alert">{catalogError}</p>}',
'          {listing.folders.map(folder => <div className="cms-file-row" key={folder}><span>{folder}</span></div>)}',
'        </div>'
) -join $nl
$newCatalog = @(
'        <div className="cms-section-card">',
'          <div className="cms-heading-row"><h2>Альбомы сайта</h2><button className="cms-secondary" disabled={catalogsRefreshing} onClick={() => void refreshCatalogs()}><RefreshCw size={16}/> {catalogsRefreshing ? "Обновление…" : "Обновить"}</button></div>',
'          <p>Публичные альбомы из Tigris. Группировка совпадает с главной страницей: уникальные thumb-превью по первому каталогу пути.</p>',
'          <p>Альбомов: {publicAlbums.length} · Фотографий: {publicAlbums.reduce((sum, item) => sum + item.count, 0)}</p>',
'          {catalogUpdatedAt && <small className="cms-hint">Ответ получен: {new Date(catalogUpdatedAt).toLocaleString("ru-RU")} · серверный кэш может сохранять ответ до 30 секунд.</small>}',
'          {catalogError && <p className="cms-error" role="alert">{catalogError}</p>}',
'          {catalogWarning && <p className="cms-error" role="alert">{catalogWarning}</p>}',
'          {!publicAlbums.length && !catalogsRefreshing && !catalogError',
'            ? <p>Публичных альбомов пока нет.</p>',
'            : publicAlbums.map(item => <div className="cms-file-row" key={item.path || "__root__"}><span><strong>{item.title}</strong><small className="cms-hint">Путь: {item.path || "[корень]"}</small></span><strong>{item.count} фото</strong></div>)}',
'        </div>'
) -join $nl
if (([regex]::Matches($text,[regex]::Escape($oldCatalog))).Count -ne 1) { throw "Catalog UI block anchor not found exactly once." }
$text = $text.Replace($oldCatalog,$newCatalog)

$finish = '      if (!report.length) setFiles([]);' + $nl + '      await refresh();'
if (-not $text.Contains($finish)) { throw "Upload completion anchor not found." }
$text = $text.Replace($finish,$finish + $nl + '      await refreshCatalogs();')
$delete = '      setNotice("Фотография и её метаданные удалены."); await refresh();'
if (([regex]::Matches($text,[regex]::Escape($delete))).Count -ne 1) { throw "Delete completion anchor not found." }
$text = $text.Replace($delete,$delete + ' await refreshCatalogs();')

[IO.File]::WriteAllText($sourcePath,$text,$utf8)
"PATCH_APPLIED: public albums now mirror App.tsx Tigris thumb grouping."
"MEGA folder creation is separate and explicitly labelled."
"BACKUP=$backup"

$testLog = Join-Path $env:TEMP "fotolab-public-albums-test-$stamp.log"
& npm.cmd test *> $testLog
$testExit = $LASTEXITCODE
"TEST_EXIT=$testExit"
if ($testExit -ne 0) { Copy-Item $backup $sourcePath -Force; "ROLLBACK: tests failed. LOG=$testLog"; Get-Content $testLog -Tail 18; throw "TESTS_FAILED" }
Select-String -Path $testLog -Pattern '# tests|# pass|# fail|# duration_ms' | ForEach-Object { $_.Line.Trim() }

$buildLog = Join-Path $env:TEMP "fotolab-public-albums-build-$stamp.log"
& npm.cmd run build *> $buildLog
$buildExit = $LASTEXITCODE
"BUILD_EXIT=$buildExit"
if ($buildExit -ne 0) { Copy-Item $backup $sourcePath -Force; "ROLLBACK: build failed. LOG=$buildLog"; Get-Content $buildLog -Tail 22; throw "BUILD_FAILED" }
Select-String -Path $buildLog -Pattern 'built in|warning|error' | ForEach-Object { $_.Line.Trim() }

$deployLog = Join-Path $env:TEMP "fotolab-public-albums-deploy-$stamp.log"
& npx.cmd wrangler deploy --config (Join-Path $root "wrangler.jsonc") *> $deployLog
$deployExit = $LASTEXITCODE
"DEPLOY_EXIT=$deployExit"
Select-String -Path $deployLog -Pattern 'Uploaded fotolab|Success!|Current Version ID|https://fotolab' | ForEach-Object { $_.Line.Trim() }
if ($deployExit -ne 0) { "DEPLOY_FAILED; patched source and build retained. LOG=$deployLog"; Get-Content $deployLog -Tail 18; throw "DEPLOY_FAILED" }
"RESULT=DEPLOYED"