import fs from "node:fs";
import path from "node:path";

const root = "C:\\Users\\Admin\\Desktop\\RICE\\fotolab";
const adminPath = path.join(root, "src", "AdminCms.tsx");
const cssPath = path.join(root, "src", "style.css");

function once(text, before, after, label) {
  const at = text.indexOf(before);
  if (at < 0) throw new Error("ANCHOR_NOT_FOUND:" + label);
  if (text.indexOf(before, at + before.length) >= 0) throw new Error("ANCHOR_NOT_UNIQUE:" + label);
  return text.slice(0, at) + after + text.slice(at + before.length);
}

if (!fs.existsSync(adminPath) || !fs.existsSync(cssPath)) throw new Error("REQUIRED_FILE_MISSING");

let admin = fs.readFileSync(adminPath, "utf8").replace(/\r\n/g, "\n");
let css = fs.readFileSync(cssPath, "utf8").replace(/\r\n/g, "\n");
const originalAdmin = admin;
const originalCss = css;

const albumStartMarker = '        <div className="cms-section-card">\n          <div className="cms-heading-row"><h2>Альбомы сайта</h2>';
const albumEndMarker = '        </section>\n        <details className="cms-section-card cms-mega-collapsible">';
const albumStart = admin.indexOf(albumStartMarker);
const albumEnd = admin.indexOf(albumEndMarker, albumStart + albumStartMarker.length);
if (albumStart < 0 || albumEnd < 0) throw new Error("PUBLIC_ALBUM_BLOCK_NOT_FOUND");
const publicAlbumsBlock = admin.slice(albumStart, albumEnd).trimEnd();
admin = admin.slice(0, albumStart) + admin.slice(albumEnd);

const oldMediaHeading = [
  '          <div className="cms-admin-group-heading">',
  '            <h2 id="cms-admin-media-title">Фотографии и альбомы</h2>',
  '            <p>Загрузка оригиналов и выбор папки назначения. Публичные альбомы формируются отдельно по превью Tigris.</p>',
  '          </div>'
].join("\n");
const newPipelineHeading = [
  '          <div className="cms-admin-group-heading">',
  '            <h2 id="cms-admin-pipeline-title">Загрузка и публикация</h2>',
  '            <p>Общий процесс подготовки и отправки фотографий: оригиналы в MEGA, превью в Tigris, сведения о снимках в FotoLab.</p>',
  '          </div>'
].join("\n");
admin = once(admin, oldMediaHeading, newPipelineHeading, "pipeline-heading");
admin = once(admin, 'className="cms-admin-group cms-admin-group-media" aria-labelledby="cms-admin-media-title"', 'className="cms-admin-group cms-admin-group-pipeline" aria-labelledby="cms-admin-pipeline-title"', "pipeline-wrapper");

const folderUi = [
  '          <div className="cms-inline"><input value={newFolder} onChange={e => setNewFolder(e.target.value)} placeholder="Имя папки в MEGA"/><button className="cms-primary" disabled={busy} onClick={() => void createFolder()}><FolderPlus size={16}/> Создать папку</button></div>',
  '          <small className="cms-hint">Это папка архива MEGA, а не публичный альбом. Альбом появится на сайте после появления фотографий и thumb-превью в Tigris.</small>'
].join("\n");
admin = once(admin, folderUi, "", "remove-mega-folder-control-from-pipeline");

const megaAnchor = '        </section>\n        <details className="cms-section-card cms-mega-collapsible">';
const megaOpen = [
  '        </section>',
  '        <section className="cms-admin-group cms-admin-group-mega" aria-labelledby="cms-admin-mega-title">',
  '          <div className="cms-admin-group-heading">',
  '            <h2 id="cms-admin-mega-title">MEGA</h2>',
  '            <p>Архив оригиналов: папки, файлы и диагностика подключения.</p>',
  '          </div>',
  '          <div className="cms-section-card">',
  '            <h3>Папки архива</h3>',
  '            <p>Создание каталогов MEGA для организации оригиналов.</p>',
  '            <div className="cms-inline"><input value={newFolder} onChange={e => setNewFolder(e.target.value)} placeholder="Имя папки в MEGA"/><button className="cms-primary" disabled={busy} onClick={() => void createFolder()}><FolderPlus size={16}/> Создать папку</button></div>',
  '          </div>',
  '        <details className="cms-section-card cms-mega-collapsible">'
].join("\n");
admin = once(admin, megaAnchor, megaOpen, "open-mega-module");

admin = once(admin, '          <PreviewGenerationJournal session={session!} />\n', "", "remove-preview-journal-from-integrity");
admin = once(admin, 'className="cms-admin-group cms-admin-group-storage" aria-labelledby="cms-admin-storage-title"', 'className="cms-admin-group cms-admin-group-integrity" aria-labelledby="cms-admin-integrity-title"', "integrity-wrapper");
admin = admin.replaceAll('cms-admin-storage-title', 'cms-admin-integrity-title');
admin = once(admin, 'id="cms-admin-integrity-title">Контроль хранилища</h2>', 'id="cms-admin-integrity-title">Контроль целостности</h2>', "integrity-title");
admin = once(
  admin,
  'Аудит подтверждает физическое наличие оригиналов и обеих версий превью. Журнал показывает историю попыток их создания.',
  'Сверяет наличие оригиналов, превью и связанных записей. Проверка охватывает несколько модулей и поэтому остаётся общей.',
  "integrity-description"
);

const afterMegaAnchor = '        </details>\n        <section className="cms-admin-group cms-admin-group-integrity" aria-labelledby="cms-admin-integrity-title">';
const tigrisBlock = [
  '        </details>',
  '        </section>',
  '        <section className="cms-admin-group cms-admin-group-tigris" aria-labelledby="cms-admin-tigris-title">',
  '          <div className="cms-admin-group-heading">',
  '            <h2 id="cms-admin-tigris-title">TIGRIS</h2>',
  '            <p>Хранилище производных файлов thumb/hover, публичных альбомов и журнал генерации превью.</p>',
  '          </div>',
  publicAlbumsBlock,
  '          <PreviewGenerationJournal session={session!} />',
  '        </section>',
  '        <section className="cms-admin-group cms-admin-group-integrity" aria-labelledby="cms-admin-integrity-title">'
].join("\n");
admin = once(admin, afterMegaAnchor, tigrisBlock, "insert-tigris-module");

const geoAnchor = '        <div className="cms-admin-group cms-admin-group-geo">';
const fotoLabOpen = [
  '        <section className="cms-admin-group cms-admin-group-fotolab" aria-labelledby="cms-admin-fotolab-title">',
  '          <div className="cms-admin-group-heading">',
  '            <h2 id="cms-admin-fotolab-title">FotoLab</h2>',
  '            <p>Функции фотосистемы: метаданные, география коллекции, пользователи и права доступа.</p>',
  '          </div>',
  '        <div className="cms-admin-group cms-admin-group-geo">'
].join("\n");
admin = once(admin, geoAnchor, fotoLabOpen, "open-fotolab-module");

const usersEndAnchor = '        </section>\n        <div className="cms-section-card">\n          <h2>Оформление</h2>';
const usersEndReplacement = [
  '        </section>',
  '        </section>',
  '        <section className="cms-admin-group cms-admin-group-interface" aria-labelledby="cms-admin-interface-title">',
  '          <div className="cms-admin-group-heading">',
  '            <h2 id="cms-admin-interface-title">Интерфейс и оформление</h2>',
  '            <p>Визуальные настройки публичной галереи, не относящиеся к одному хранилищу.</p>',
  '          </div>',
  '        <div className="cms-section-card">',
  '          <h3>Настройки галереи</h3>'
].join("\n");
admin = once(admin, usersEndAnchor, usersEndReplacement, "close-fotolab-open-interface");
admin = once(admin, '        </div>\n        {settingsError &&', '        </div>\n        </section>\n        {settingsError &&', "close-interface-module");

const oldSummary = '        <p className="cms-admin-summary">Оригиналы хранятся в <strong>MEGA</strong>, превью галереи — в <strong>Tigris</strong>; метаданные фотографий, геопозиции и данные доступа — в <strong>Supabase</strong>.</p>';
const newSummary = '        <p className="cms-admin-summary"><strong>MEGA</strong> — архив оригиналов; <strong>TIGRIS</strong> — превью и публичные альбомы; <strong>FotoLab</strong> — фотокаталог, геоданные и управление доступом; <strong>Supabase</strong> — база данных и авторизация.</p>';
admin = once(admin, oldSummary, newSummary, "top-module-summary");

const oldJournalCss = ".cms-admin-group-storage .cms-preview-journal";
const journalCssCount = css.split(oldJournalCss).length - 1;
if (journalCssCount < 1) throw new Error("JOURNAL_CSS_SELECTOR_NOT_FOUND");
css = css.split(oldJournalCss).join(".cms-admin-group-tigris .cms-preview-journal");
css += "\n.cms-shell .cms-admin-group-fotolab>.cms-admin-group{margin:0}\n";

const required = [
  ["pipeline", 'className="cms-admin-group cms-admin-group-pipeline"'],
  ["mega", 'className="cms-admin-group cms-admin-group-mega"'],
  ["tigris", 'className="cms-admin-group cms-admin-group-tigris"'],
  ["integrity", 'className="cms-admin-group cms-admin-group-integrity"'],
  ["fotolab", 'className="cms-admin-group cms-admin-group-fotolab"'],
  ["interface", 'className="cms-admin-group cms-admin-group-interface"'],
  ["storageAudit", "<StorageAudit session={session!} />"],
  ["previewJournal", "<PreviewGenerationJournal session={session!} />"],
  ["geoManager", "<GeoManager "],
  ["registeredUsers", "<RegisteredUsersManager />"],
  ["trustedUsers", "<TrustedUsersManager />"]
];
for (const [label, marker] of required) {
  if (!admin.includes(marker)) throw new Error("VALIDATION_MISSING:" + label);
}
if (admin.includes("cms-admin-group-media") || admin.includes('cms-admin-group-storage" aria-labelledby="cms-admin-storage-title')) {
  throw new Error("VALIDATION_OLD_GROUP_REMAINS");
}
if ((admin.match(/<PreviewGenerationJournal /g) || []).length !== 1) throw new Error("VALIDATION_PREVIEW_JOURNAL_COUNT");
if ((admin.match(/<StorageAudit /g) || []).length !== 1) throw new Error("VALIDATION_STORAGE_AUDIT_COUNT");

const stamp = new Date().toISOString().replace(/[-:TZ.]/g, "").slice(0, 14);
const adminBackup = adminPath + ".pre-module-reorg-" + stamp + ".bak";
const cssBackup = cssPath + ".pre-module-reorg-" + stamp + ".bak";
fs.copyFileSync(adminPath, adminBackup);
fs.copyFileSync(cssPath, cssBackup);
fs.writeFileSync(adminPath, admin, "utf8");
fs.writeFileSync(cssPath, css, "utf8");

console.log("PATCH_APPLIED=ADMIN_MODULE_REORG");
console.log("MODULES=MEGA,TIGRIS,FOTOLAB");
console.log("COMMON=UPLOAD_PUBLISH,INTEGRITY,INTERFACE");
console.log("PREVIEW_JOURNAL=TIGRIS");
console.log("STORAGE_AUDIT=COMMON");
console.log("CSS_JOURNAL_SELECTORS=" + journalCssCount);
console.log("ADMIN_BACKUP=" + adminBackup);
console.log("CSS_BACKUP=" + cssBackup);
console.log("SOURCE_CHANGED=" + (admin !== originalAdmin));
console.log("CSS_CHANGED=" + (css !== originalCss));
