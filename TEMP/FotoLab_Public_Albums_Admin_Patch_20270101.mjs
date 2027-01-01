import fs from "node:fs";
import path from "node:path";

const root = "C:/Users/Admin/Desktop/RICE/fotolab";
const sourcePath = path.join(root, "src", "AdminCms.tsx");
if (!fs.existsSync(path.join(root, "package.json"))) throw new Error("FOTOLAB_PACKAGE_JSON_NOT_FOUND");
if (!fs.existsSync(sourcePath)) throw new Error("ADMINCMS_NOT_FOUND");

const stamp = new Date().toISOString().replace(/[-:TZ.]/g, "").slice(0, 14);
const backup = sourcePath + ".pre-public-albums-" + stamp + ".bak";
const original = fs.readFileSync(sourcePath, "utf8");
let text = original.replace(/\r\n/g, "\n");

function replaceExactly(source, oldValue, newValue, label) {
  const count = source.split(oldValue).length - 1;
  if (count !== 1) throw new Error(label + "_MATCH_COUNT_" + count);
  return source.replace(oldValue, newValue);
}

if (!text.includes("type PublicAlbum =")) {
  text = replaceExactly(
    text,
    "export default function AdminCms() {",
    "type PublicAlbum = { path: string; title: string; count: number };\n\nexport default function AdminCms() {",
    "PUBLIC_ALBUM_TYPE_ANCHOR"
  );
}

if (!text.includes("const [publicAlbums, setPublicAlbums]")) {
  text = replaceExactly(
    text,
    '  const [catalogError, setCatalogError] = useState("");',
    [
      '  const [catalogError, setCatalogError] = useState("");',
      '  const [catalogWarning, setCatalogWarning] = useState("");',
      '  const [catalogUpdatedAt, setCatalogUpdatedAt] = useState<string | null>(null);',
      '  const [publicAlbums, setPublicAlbums] = useState<PublicAlbum[]>([]);'
    ].join("\n"),
    "PUBLIC_ALBUM_STATE_ANCHOR"
  );
}

const handlerPattern = /  async function refreshCatalogs\(\) \{[\s\S]*?\r?\n  \}\r?\n(?=  async function deletePhoto)/g;
if ([...text.matchAll(handlerPattern)].length !== 1) throw new Error("REFRESH_HANDLER_MATCH_COUNT");
const handler = [
'  async function refreshCatalogs() {',
'    if (!isAdmin || catalogsRefreshing) return;',
'    setCatalogsRefreshing(true);',
'    setCatalogError("");',
'    setCatalogWarning("");',
'    try {',
'      // Mirror App.tsx: unique public thumb paths from Tigris, grouped by first folder; hover is ignored.',
'      const response = await fetch("/api/gallery/previews", { cache: "no-store" });',
'      const payload = await response.json().catch(() => ({})) as { ok?: boolean; error?: string; previews?: Array<{ path?: unknown }> };',
'      if (!response.ok || payload.ok !== true || !Array.isArray(payload.previews)) {',
'        throw new Error(payload.error || "Не удалось получить публичный каталог превью.");',
'      }',
'      const photoPaths = new Set<string>();',
'      for (const entry of payload.previews) {',
'        if (typeof entry.path !== "string") continue;',
'        let relativePath = entry.path;',
'        if (relativePath.startsWith("hover/")) continue;',
'        if (relativePath.startsWith("thumb/")) relativePath = relativePath.slice(6);',
'        if (!relativePath.toLowerCase().endsWith(".webp")) continue;',
'        const photoPath = relativePath.slice(0, -5);',
'        if (!photoPath || photoPath.split("/").some(part => !part || part === "." || part === "..")) continue;',
'        photoPaths.add(photoPath);',
'      }',
'      const groupCounts = new Map<string, number>();',
'      for (const photoPath of photoPaths) {',
'        const slash = photoPath.indexOf("/");',
'        const path = slash < 0 ? "" : photoPath.slice(0, slash);',
'        groupCounts.set(path, (groupCounts.get(path) || 0) + 1);',
'      }',
'      const albums = Array.from(groupCounts.entries()).map(([path, count]) => ({',
'        path, title: path ? path.split("/").pop() ?? path : "Корень", count',
'      })).sort((a, b) => a.title.localeCompare(b.title, "ru"));',
'      setPublicAlbums(albums);',
'      setCatalogUpdatedAt(new Date().toISOString());',
'      if (payload.previews.length >= 1000) setCatalogWarning("API вернул 1000 объектов — достигнут предел выдачи. Полнота списка не подтверждена.");',
'    } catch (e) {',
'      setCatalogError(e instanceof Error ? e.message : "Не удалось обновить публичные альбомы.");',
'    } finally {',
'      setCatalogsRefreshing(false);',
'    }',
'  }'
].join("\n");
text = text.replace(handlerPattern, handler + "\n");

const effectAnchor = '  useEffect(() => { if (isAdmin) void refresh(); }, [isAdmin]);';
if (!text.includes("void refreshCatalogs(); }, [isAdmin]")) {
  text = replaceExactly(text, effectAnchor, effectAnchor + '\n  useEffect(() => { if (isAdmin) void refreshCatalogs(); }, [isAdmin]);', "PUBLIC_ALBUM_INITIAL_LOAD_EFFECT");
}

const uploadAnchor = '<label>Каталог назначения<select value={album} onChange={e => setAlbum(e.target.value)}><option value="">Корень Originals</option>{listing.folders.map(folder => <option key={folder} value={folder}>{folder}</option>)}</select></label>';
const uploadReplacement = uploadAnchor + '\n' +
'          <div className="cms-inline"><input value={newFolder} onChange={e => setNewFolder(e.target.value)} placeholder="Имя папки в MEGA"/><button className="cms-primary" disabled={busy} onClick={() => void createFolder()}><FolderPlus size={16}/> Создать папку</button></div>\n' +
'          <small className="cms-hint">Это папка архива MEGA, а не публичный альбом. Альбом появится на сайте после появления фотографий и thumb-превью в Tigris.</small>';
text = replaceExactly(text, uploadAnchor, uploadReplacement, "UPLOAD_DESTINATION_ANCHOR");

const catalogPattern = /        <div className="cms-section-card">\r?\n          <h2>Каталоги<\/h2>\r?\n[\s\S]*?          \{listing\.folders\.map\(folder => <div className="cms-file-row" key=\{folder\}><span>\{folder\}<\/span><\/div>\)\}\r?\n        <\/div>/g;
if ([...text.matchAll(catalogPattern)].length !== 1) throw new Error("MEGA_CATALOG_BLOCK_MATCH_COUNT");
const catalogUi = [
'        <div className="cms-section-card">',
'          <div className="cms-heading-row"><h2>Альбомы сайта</h2><button className="cms-secondary" disabled={catalogsRefreshing} onClick={() => void refreshCatalogs()}><RefreshCw size={16}/> {catalogsRefreshing ? "Обновление…" : "Обновить"}</button></div>',
'          <p>Публичные альбомы из Tigris. Группировка совпадает с главной страницей: уникальные thumb-превью по первому каталогу пути.</p>',
'          <p>Альбомов: {publicAlbums.length} · Фотографий: {publicAlbums.reduce((sum, item) => sum + item.count, 0)}</p>',
'          {catalogUpdatedAt && <small className="cms-hint">Ответ получен: {new Date(catalogUpdatedAt).toLocaleString("ru-RU")} · серверный кэш может сохранять ответ до 30 секунд.</small>}',
'          {catalogError && <p className="cms-error" role="alert">{catalogError}</p>}',
'          {catalogWarning && <p className="cms-error" role="alert">{catalogWarning}</p>}',
'          {!publicAlbums.length && !catalogsRefreshing && !catalogError ? <p>Публичных альбомов пока нет.</p> : publicAlbums.map(item => <div className="cms-file-row" key={item.path || "__root__"}><span><strong>{item.title}</strong><small className="cms-hint">Путь: {item.path || "[корень]"}</small></span><strong>{item.count} фото</strong></div>)}',
'        </div>'
].join("\n");
text = text.replace(catalogPattern, catalogUi);

text = replaceExactly(
  text,
  '      if (!report.length) setFiles([]);\n      await refresh();',
  '      if (!report.length) setFiles([]);\n      await refresh();\n      await refreshCatalogs();',
  "UPLOAD_COMPLETE_REFRESH"
);
text = replaceExactly(
  text,
  '      setNewFolder(""); setNotice("Каталог создан в MEGA."); await refresh();',
  '      setNewFolder(""); setNotice("Папка создана в MEGA."); await refresh(); await refreshCatalogs();',
  "CREATE_MEGA_FOLDER_NOTICE"
);
text = replaceExactly(
  text,
  '      setNotice("Фотография и её метаданные удалены."); await refresh();',
  '      setNotice("Фотография и её метаданные удалены."); await refresh(); await refreshCatalogs();',
  "DELETE_COMPLETE_REFRESH"
);
text = replaceExactly(
  text,
  '            <p>Загрузка оригиналов, выбор каталога и управление альбомами.</p>',
  '            <p>Загрузка оригиналов и выбор папки назначения. Публичные альбомы формируются отдельно по превью Tigris.</p>',
  "MEDIA_GROUP_DESCRIPTION"
);

fs.copyFileSync(sourcePath, backup);
fs.writeFileSync(sourcePath, text, "utf8");
console.log("PATCH_APPLIED=PUBLIC_TIGRIS_ALBUMS");
console.log("SOURCE=src/AdminCms.tsx");
console.log("BACKUP=" + backup);
console.log("MEGA_FOLDER_CREATION=SEPARATE_UPLOAD_PANEL");
console.log("PUBLIC_ALBUM_REFRESH=/api/gallery/previews");
