$ErrorActionPreference='Stop'
$root='C:\Users\Admin\Desktop\RICE\fotolab\src'
$p=Join-Path $root 'StorageAudit.tsx'
$s=[IO.File]::ReadAllText($p)
$s=[regex]::Replace($s,"\r\n","\n")
if($s.Contains('beginPreviewRun(targets.length, session.user.id, "storage_audit")')){'STORAGE_AUDIT_JOURNAL=ALREADY_PATCHED';exit 0}
function RR([string]$src,[string]$pattern,[string]$replacement,[string]$tag){
  $m=[regex]::Matches($src,$pattern)
  if($m.Count -ne 1){throw ("REGEX_MATCH_COUNT:"+$tag+":"+$m.Count)}
  return [regex]::Replace($src,$pattern,[System.Text.RegularExpressions.MatchEvaluator]{param($x) $replacement},1)
}
$imp='import { makeWebp } from "./lib/image-processing";'
if(!$s.Contains($imp)){throw 'IMPORT_ANCHOR_MISSING'}
$s=$s.Replace($imp,$imp+[Environment]::NewLine+'import { beginPreviewRun, beginPreviewAttempt, updatePreviewAttempt, finishPreviewRun } from "./lib/preview-generation-tracker";')
$s=RR $s '(?m)(    let alreadyPresent = 0;\s*const failures: string\[\] = \[\];)' @'
$1
    const previewJournalRun = await beginPreviewRun(targets.length, session.user.id, "storage_audit");
    let journalAttempted = 0;
    let journalCreatedPairs = 0;
    let journalSkippedPairs = 0;
    let journalFailedFiles = 0;
    let journalPartialFiles = 0;
'@ 'run-counters'
$s=RR $s '(?m)(        const row = targets\[index\];)' @'
$1
        const journalAttemptId = await beginPreviewAttempt(previewJournalRun, row.originalPath);
        if (journalAttemptId) journalAttempted++;
        let journalCreatedForFile = 0;
        let journalExistingForFile = 0;
        let journalErrorStage = "source";
        let journalErrorMessage = "";
        let webpStarted = false;
        let webpCreated = false;
'@ 'attempt-start'
$s=RR $s '(?m)(          const source = await fetch\("/api/mega/admin/source\?path=")' @'
          if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
            { source_requested_at: new Date().toISOString(), last_stage: "source_requested" });
$1
'@ 'source-request'
$s=RR $s '(?m)(          const original = await source\.blob\(\);)' @'
$1
          if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
            { source_downloaded_at: new Date().toISOString(), source_bytes: original.size, last_stage: "source_downloaded" });
'@ 'source-download'
$s=RR $s '(?m)(            if \(variant\.exists\) continue;)' @'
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
'@ 'already-present'
$s=RR $s '(?m)(            const webp = await makeWebp\(original, variant\.maxSide, variant\.quality\);)' @'
$1
            if (journalAttemptId && !webpCreated) {
              webpCreated = true;
              await updatePreviewAttempt(previewJournalRun, journalAttemptId,
                { webp_created_at: new Date().toISOString(), last_stage: "webp_created" });
            }
            journalErrorStage = variant.kind + "_upload";
            if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId,
              variant.kind === "thumb" ? { thumb_upload_started_at: new Date().toISOString(), last_stage: "thumb_upload_started" } : { hover_upload_started_at: new Date().toISOString(), last_stage: "hover_upload_started" });
'@ 'webp-stage'
$oldResult='(?m)^\s*if \(result\.created\) created\+\+;\s*\r?\n\s*else alreadyPresent\+\+;'
$newResult=@'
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
'@
$s=RR $s $oldResult $newResult 'save-result'
$s=RR $s '(?m)(        \}\s*catch \(cause\) \{)' @'
          const skipped = journalCreatedForFile === 0 && journalExistingForFile >= 2;
          if (journalAttemptId) await updatePreviewAttempt(previewJournalRun, journalAttemptId, {
            status: skipped ? "skipped" : "completed",
            completed_at: new Date().toISOString(),
            last_stage: skipped ? "previews_already_present" : "previews_ready"
          });
          if (skipped) journalSkippedPairs++;
          else journalCreatedPairs++;
$1
'@ 'attempt-success'
$s=RR $s '(?m)(          failures\.push\(row\.originalPath \+ ": " \+)' @'
          journalErrorMessage = cause instanceof Error ? cause.message : "Preview repair failed.";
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
$1
'@ 'attempt-failure'
$s=RR $s '(?m)(      await runPreviewCheck\(true\);)' @'
      await finishPreviewRun(previewJournalRun, {
        attemptedFiles: journalAttempted,
        createdPairs: journalCreatedPairs,
        skippedPairs: journalSkippedPairs,
        failedFiles: journalFailedFiles,
        partialFiles: journalPartialFiles
      });
$1
'@ 'run-finish'
$stamp=Get-Date -Format 'yyyyMMddHHmmss'
Copy-Item $p ($p+'.pre-journal-writer-'+$stamp+'.bak')
[IO.File]::WriteAllText($p,$s,[Text.UTF8Encoding]::new($false))
'STORAGE_AUDIT_JOURNAL=INSTRUMENTED'
'BACKUP='+$stamp
