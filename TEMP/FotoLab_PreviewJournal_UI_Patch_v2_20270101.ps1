$ErrorActionPreference='Stop'
$root='C:\Users\Admin\Desktop\RICE\fotolab\src'
$p=Join-Path $root 'PreviewGenerationJournal.tsx'
$s=[IO.File]::ReadAllText($p)
if($s.Contains('details?.source === "admin_upload"')){'JOURNAL_UI=ALREADY_PATCHED';exit 0}
function ReplaceUniqueText([string]$src,[string]$old,[string]$new,[string]$tag){
  $i=$src.IndexOf($old,[StringComparison]::Ordinal)
  if($i -lt 0){throw "ANCHOR_NOT_FOUND:$tag"}
  if($src.IndexOf($old,$i+$old.Length,[StringComparison]::Ordinal) -ge 0){throw "ANCHOR_NOT_UNIQUE:$tag"}
  return $src.Substring(0,$i)+$new+$src.Substring($i+$old.Length)
}
$s=ReplaceUniqueText $s '  error_message: string | null;' ('  error_message: string | null;'+[Environment]::NewLine+'  details?: Record<string, unknown> | null;') 'details-type'
$s=ReplaceUniqueText $s '.select("id,run_id,original_path,started_at,completed_at,status,last_stage,source_requested_at,source_downloaded_at,original_last_modified,source_bytes,webp_started_at,webp_created_at,thumb_key,thumb_upload_started_at,thumb_saved_at,thumb_bytes,thumb_created,hover_key,hover_upload_started_at,hover_saved_at,hover_bytes,hover_created,error_stage,error_code,error_message")' '.select("id,run_id,original_path,started_at,completed_at,status,last_stage,source_requested_at,source_downloaded_at,original_last_modified,source_bytes,webp_started_at,webp_created_at,thumb_key,thumb_upload_started_at,thumb_saved_at,thumb_bytes,thumb_created,hover_key,hover_upload_started_at,hover_saved_at,hover_bytes,hover_created,error_stage,error_code,error_message,details")' 'details-select'

$sourcePattern='\{item\.source_downloaded_at \? ".*?" : item\.source_requested_at \? ".*?" : ".*?"\}'
$sourceReplacement='{item.details?.source === "admin_upload" ? "\u041b\u043e\u043a\u0430\u043b\u044c\u043d\u044b\u0439 \u043e\u0440\u0438\u0433\u0438\u043d\u0430\u043b \u0432\u044b\u0431\u0440\u0430\u043d \u0432 \u0431\u0440\u0430\u0443\u0437\u0435\u0440\u0435" : item.source_downloaded_at ? "\u041e\u0440\u0438\u0433\u0438\u043d\u0430\u043b \u0441\u043a\u0430\u0447\u0430\u043d \u0438\u0437 MEGA" : item.source_requested_at ? "\u0417\u0430\u043f\u0440\u043e\u0441 \u043e\u0440\u0438\u0433\u0438\u043d\u0430\u043b\u0430 \u043d\u0430\u0447\u0430\u0442, \u043e\u0442\u0432\u0435\u0442 \u043d\u0435 \u043f\u043e\u0434\u0442\u0432\u0435\u0440\u0436\u0434\u0451\u043d" : "\u0418\u0441\u0442\u043e\u0447\u043d\u0438\u043a \u043d\u0435 \u043f\u043e\u0434\u0442\u0432\u0435\u0440\u0436\u0434\u0451\u043d"}'
$m=[regex]::Matches($s,$sourcePattern); if($m.Count -ne 1){throw "SOURCE_LABEL_COUNT=$($m.Count)"}
$s=[regex]::Replace($s,$sourcePattern,[System.Text.RegularExpressions.MatchEvaluator]{param($x) $sourceReplacement},1)

$thumbPattern='\{item\.status === "skipped" \? ".*?" : item\.thumb_saved_at \? \(item\.thumb_created \? ".*?" : ".*?"\) : item\.thumb_upload_started_at \? ".*?" : ".*?"\}'
$thumbReplacement='{item.status === "skipped" || item.thumb_created === false ? "\u0423\u0436\u0435 \u043f\u0440\u0438\u0441\u0443\u0442\u0441\u0442\u0432\u043e\u0432\u0430\u043b" : item.thumb_saved_at ? "\u0421\u043e\u0437\u0434\u0430\u043d" : item.thumb_upload_started_at ? "\u041e\u0442\u043f\u0440\u0430\u0432\u043a\u0430 \u043d\u0430\u0447\u0430\u0442\u0430, \u043e\u0442\u0432\u0435\u0442 \u043d\u0435 \u043f\u043e\u0434\u0442\u0432\u0435\u0440\u0436\u0434\u0451\u043d" : "\u041d\u0435 \u043f\u043e\u0434\u0442\u0432\u0435\u0440\u0436\u0434\u0451\u043d"}'
$m=[regex]::Matches($s,$thumbPattern); if($m.Count -ne 1){throw "THUMB_LABEL_COUNT=$($m.Count)"}
$s=[regex]::Replace($s,$thumbPattern,[System.Text.RegularExpressions.MatchEvaluator]{param($x) $thumbReplacement},1)

$hoverPattern='\{item\.status === "skipped" \? ".*?" : item\.hover_saved_at \? \(item\.hover_created \? ".*?" : ".*?"\) : item\.hover_upload_started_at \? ".*?" : ".*?"\}'
$hoverReplacement='{item.status === "skipped" || item.hover_created === false ? "\u0423\u0436\u0435 \u043f\u0440\u0438\u0441\u0443\u0442\u0441\u0442\u0432\u043e\u0432\u0430\u043b" : item.hover_saved_at ? "\u0421\u043e\u0437\u0434\u0430\u043d" : item.hover_upload_started_at ? "\u041e\u0442\u043f\u0440\u0430\u0432\u043a\u0430 \u043d\u0430\u0447\u0430\u0442\u0430, \u043e\u0442\u0432\u0435\u0442 \u043d\u0435 \u043f\u043e\u0434\u0442\u0432\u0435\u0440\u0436\u0434\u0451\u043d" : "\u041d\u0435 \u043f\u043e\u0434\u0442\u0432\u0435\u0440\u0436\u0434\u0451\u043d"}'
$m=[regex]::Matches($s,$hoverPattern); if($m.Count -ne 1){throw "HOVER_LABEL_COUNT=$($m.Count)"}
$s=[regex]::Replace($s,$hoverPattern,[System.Text.RegularExpressions.MatchEvaluator]{param($x) $hoverReplacement},1)

$journalHeading=$s.IndexOf('<h3 style={{ margin: 0 }}>')
$descEnd=$s.IndexOf('</p>',$journalHeading)
if($journalHeading -lt 0 -or $descEnd -lt 0){throw 'JOURNAL_DESCRIPTION_NOT_FOUND'}
$note='          <small style={{ display: "block", marginTop: 6, opacity: 0.7 }}>{"\u0416\u0443\u0440\u043d\u0430\u043b \u043e\u0445\u0432\u0430\u0442\u044b\u0432\u0430\u0435\u0442 \u0432\u0435\u0431-\u0437\u0430\u0433\u0440\u0443\u0437\u043a\u0443 \u0438 \u0432\u043e\u0441\u0441\u0442\u0430\u043d\u043e\u0432\u043b\u0435\u043d\u0438\u0435 \u043f\u0440\u0435\u0432\u044c\u044e. \u041b\u043e\u043a\u0430\u043b\u044c\u043d\u044b\u0439 FotoLab Batch Kit \u0432 \u043d\u0435\u0433\u043e \u043d\u0435 \u0437\u0430\u043f\u0438\u0441\u044b\u0432\u0430\u0435\u0442\u0441\u044f."}</small>'
$insertAt=$descEnd+4
$s=$s.Insert($insertAt,[Environment]::NewLine+$note)

$stamp=Get-Date -Format 'yyyyMMddHHmmss'
Copy-Item $p ($p+'.pre-journal-ui-'+$stamp+'.bak')
[IO.File]::WriteAllText($p,$s,[Text.UTF8Encoding]::new($false))
'JOURNAL_UI=UPDATED'
'BACKUP='+$stamp
