$ErrorActionPreference='Stop'
$root='C:\Users\Admin\Desktop\RICE\fotolab\src'
$p=Join-Path $root 'StorageAudit.tsx'
$s=[IO.File]::ReadAllText($p)
$s=[regex]::Replace($s,"\r\n","\n")
if($s.Contains('beginPreviewRun(targets.length, session.user.id, "storage_audit")')){'STORAGE_AUDIT_JOURNAL=ALREADY_PATCHED';exit 0}
function ReplaceOnce([string]$source,[string]$before,[string]$after,[string]$label){
  $at=$source.IndexOf($before,[StringComparison]::Ordinal)
  if($at -lt 0){throw "ANCHOR_NOT_FOUND:$label"}
  if($source.IndexOf($before,$at+$before.Length,[StringComparison]::Ordinal) -ge 0){throw "ANCHOR_NOT_UNIQUE:$label"}
  return $source.Substring(0,$at)+$after+$source.Substring($at+$before.Length)
}
$imp='import { makeWebp } from "./lib/image-processing";'
if(!$s.Contains($imp)){throw 'AUDIT_IMAGE_IMPORT_MISSING'}
$s=ReplaceOnce $s $imp ($imp+[Environment]::NewLine+'import { beginPreviewRun, beginPreviewAttempt, updatePreviewAttempt, finishPreviewRun } from "./lib/preview-generation-tracker";') 'audit-import'

$before=@'
    const failures: string[] = [];
    try {
      for (let index = 0; index < targets.length; index++) {
        const row = targets[index];
        setProgress("Создание превью " + (index + 1) + " / " + targets.length + ": " + row.originalPath);
        try {
          const source = await fetch("/api/mega/admin/source?path=" + encodeURIComponent(row.originalPath), {
'@
$after=@'
    const failures: string[] = [];
    const previewJournalRun = await beginPreviewRun(targets.length, session.user.id, "storage_audit");
    let journalAttempted = 0;
    let journalCreatedPairs = 0;
    let journalSkippedPairs = 0;
    let journalFailedFiles = 0;
    let journalPartialFiles = 0;
    try {
      for (let index = 0; index < targets.length; index++) {
        const row = targets[index];
        const journalAttemptId = await beginPreviewAttempt(previewJournalRun, row.originalPath);
        if (journalAttemptId) journalAttempted++;
        let journalCreatedForFile = 0;
        let journalExistingForFile = 0;
        let journalErrorStage = "source";
        let journalErrorMessage = "";
        let webpStarted = false;
        let webpCreated = false;
        setProgress("Создание превью " + (index + 1) + " / " + targets.length + ": " + row.originalPath);
        try {
          if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
            { source_requested_at: new Date().toISOString(), last_stage: "source_requested" });
          const source = await fetch("/api/mega/admin/source?path=" + encodeURIComponent(row.originalPath), {
'@
$s=ReplaceOnce $s $before.TrimEnd() $after.TrimEnd() 'audit-run-start'

$before=@'
          const original = await source.blob();
          if (!original.size) throw new Error("Оригинал MEGA пуст.");
          const variants = [
            { kind: "thumb" as const, exists: row.thumbExists, maxSide: 640, quality: 0.88 },
            { kind: "hover" as const, exists: row.hoverExists, maxSide: 1440, quality: 0.92 }
          ];
          for (const variant of variants) {
            if (variant.exists) continue;
            const webp = await makeWebp(original, variant.maxSide, variant.quality);
            const query = new URLSearchParams({ kind: variant.kind, path: row.originalPath });
            const response = await fetch("/api/storage/tigris?" + query.toString(), {
'@
$after=@'
          const original = await source.blob();
          if (!original.size) throw new Error("Оригинал MEGA пуст.");
          if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
            { source_downloaded_at: new Date().toISOString(), source_bytes: original.size, last_stage: "source_downloaded" });
          const variants = [
            { kind: "thumb" as const, exists: row.thumbExists, maxSide: 640, quality: 0.88 },
            { kind: "hover" as const, exists: row.hoverExists, maxSide: 1440, quality: 0.92 }
          ];
          for (const variant of variants) {
            if (variant.exists) {
              journalExistingForFile++;
              if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                variant.kind === "thumb" ? { thumb_created: false, last_stage: "thumb_already_present" } : { hover_created: false, last_stage: "hover_already_present" });
              continue;
            }
            journalErrorStage = "webp";
            if (journalAttemptId && !webpStarted) {
              webpStarted = true;
              await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                { webp_started_at: new Date().toISOString(), last_stage: "webp_started" });
            }
            const webp = await makeWebp(original, variant.maxSide, variant.quality);
            if (journalAttemptId && !webpCreated) {
              webpCreated = true;
              await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                { webp_created_at: new Date().toISOString(), last_stage: "webp_created" });
            }
            journalErrorStage = variant.kind + "_upload";
            if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
              variant.kind === "thumb" ? { thumb_upload_started_at: new Date().toISOString(), last_stage: "thumb_upload_started" } : { hover_upload_started_at: new Date().toISOString(), last_stage: "hover_upload_started" });
            const query = new URLSearchParams({ kind: variant.kind, path: row.originalPath });
            const response = await fetch("/api/storage/tigris?" + query.toString(), {
'@
$s=ReplaceOnce $s $before.TrimEnd() $after.TrimEnd() 'audit-source-webp'

$before=@'
            if (result.created) created++;
            else alreadyPresent++;
          }
        } catch (cause) {
          failures.push(row.originalPath + ": " + (cause instanceof Error ? cause.message : "ошибка создания превью"));
        }
      }
      await runPreviewCheck(true);
'@
$after=@'
            const wasCreated = result.created === true;
            if (wasCreated) {
              created++;
              journalCreatedForFile++;
            } else {
              alreadyPresent++;
              journalExistingForFile++;
            }
            if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
              variant.kind === "thumb"
                ? { thumb_saved_at: wasCreated ? new Date().toISOString() : null, thumb_bytes: webp.size, thumb_created: wasCreated, last_stage: "thumb_saved" }
                : { hover_saved_at: wasCreated ? new Date().toISOString() : null, hover_bytes: webp.size, hover_created: wasCreated, last_stage: "hover_saved" });
          }
          const skipped = journalCreatedForFile === 0 && journalExistingForFile >= 2;
          if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId, {
            status: skipped ? "skipped" : "completed",
            completed_at: new Date().toISOString(),
            last_stage: skipped ? "previews_already_present" : "previews_ready"
          });
          if (skipped) journalSkippedPairs++;
          else journalCreatedPairs++;
        } catch (cause) {
          journalErrorMessage = cause instanceof Error ? cause.message : "ошибка создания превью";
          const partial = journalCreatedForFile + journalExistingForFile > 0;
          if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId, {
            status: partial ? "partial" : "failed",
            completed_at: new Date().toISOString(),
            last_stage: "preview_failed",
            error_stage: journalErrorStage,
            error_message: journalErrorMessage
          });
          if (partial) journalPartialFiles++;
          else journalFailedFiles++;
          failures.push(row.originalPath + ": " + journalErrorMessage);
        }
      }
      await finishPreviewRun(previewJournalRun, {
        attemptedFiles: journalAttempted,
        createdPairs: journalCreatedPairs,
        skippedPairs: journalSkippedPairs,
        failedFiles: journalFailedFiles,
        partialFiles: journalPartialFiles
      });
      await runPreviewCheck(true);
'@
$s=ReplaceOnce $s $before.TrimEnd() $after.TrimEnd() 'audit-finish'

$stamp=Get-Date -Format 'yyyyMMddHHmmss'
Copy-Item $p ($p+'.pre-journal-writer-'+$stamp+'.bak')
[IO.File]::WriteAllText($p,$s,[Text.UTF8Encoding]::new($false))
'STORAGE_AUDIT_JOURNAL=INSTRUMENTED'
'BACKUP='+$stamp
