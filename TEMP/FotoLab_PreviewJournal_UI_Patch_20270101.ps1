$ErrorActionPreference='Stop'
$root='C:\Users\Admin\Desktop\RICE\fotolab\src'
$p=Join-Path $root 'PreviewGenerationJournal.tsx'
$s=[IO.File]::ReadAllText($p)
$s=[regex]::Replace($s,"\r\n","\n")
if($s.Contains('details?.source === "admin_upload"')){'JOURNAL_UI=ALREADY_PATCHED';exit 0}
function ReplaceOnce([string]$source,[string]$before,[string]$after,[string]$label){
  $at=$source.IndexOf($before,[StringComparison]::Ordinal)
  if($at -lt 0){throw "ANCHOR_NOT_FOUND:$label"}
  if($source.IndexOf($before,$at+$before.Length,[StringComparison]::Ordinal) -ge 0){throw "ANCHOR_NOT_UNIQUE:$label"}
  return $source.Substring(0,$at)+$after+$source.Substring($at+$before.Length)
}
$s=ReplaceOnce $s '  error_message: string | null;' ('  error_message: string | null;'+[Environment]::NewLine+'  details?: Record<string, unknown> | null;') 'journal-details-type'
$before='.select("id,run_id,original_path,started_at,completed_at,status,last_stage,source_requested_at,source_downloaded_at,original_last_modified,source_bytes,webp_started_at,webp_created_at,thumb_key,thumb_upload_started_at,thumb_saved_at,thumb_bytes,thumb_created,hover_key,hover_upload_started_at,hover_saved_at,hover_bytes,hover_created,error_stage,error_code,error_message")'
$after='.select("id,run_id,original_path,started_at,completed_at,status,last_stage,source_requested_at,source_downloaded_at,original_last_modified,source_bytes,webp_started_at,webp_created_at,thumb_key,thumb_upload_started_at,thumb_saved_at,thumb_bytes,thumb_created,hover_key,hover_upload_started_at,hover_saved_at,hover_bytes,hover_created,error_stage,error_code,error_message,details")'
$s=ReplaceOnce $s $before $after 'journal-select-details'

$sourcePattern='\{item\.source_downloaded_at \? ".*?" : item\.source_requested_at \? ".*?" : ".*?"\}'
$sourceReplacement='{item.details?.source === "admin_upload" ? "Локальный оригинал выбран в браузере" : item.source_downloaded_at ? "Оригинал скачан из MEGA" : item.source_requested_at ? "Запрос оригинала начат, ответ не подтверждён" : "Источник не подтверждён"}'
if([regex]::Matches($s,$sourcePattern).Count -ne 1){throw 'JOURNAL_SOURCE_LABEL_NOT_UNIQUE'}
$s=[regex]::Replace($s,$sourcePattern,[System.Text.RegularExpressions.MatchEvaluator]{param($m) $sourceReplacement},1)

$thumbPattern='\{item\.status === "skipped" \? ".*?" : item\.thumb_saved_at \? \(item\.thumb_created \? ".*?" : ".*?"\) : item\.thumb_upload_started_at \? ".*?" : ".*?"\}'
$thumbReplacement='{item.status === "skipped" || item.thumb_created === false ? "Уже присутствовал" : item.thumb_saved_at ? "Создан" : item.thumb_upload_started_at ? "Отправка начата, ответ не подтверждён" : "Не подтверждён"}'
if([regex]::Matches($s,$thumbPattern).Count -ne 1){throw 'JOURNAL_THUMB_LABEL_NOT_UNIQUE'}
$s=[regex]::Replace($s,$thumbPattern,[System.Text.RegularExpressions.MatchEvaluator]{param($m) $thumbReplacement},1)

$hoverPattern='\{item\.status === "skipped" \? ".*?" : item\.hover_saved_at \? \(item\.hover_created \? ".*?" : ".*?"\) : item\.hover_upload_started_at \? ".*?" : ".*?"\}'
$hoverReplacement='{item.status === "skipped" || item.hover_created === false ? "Уже присутствовал" : item.hover_saved_at ? "Создан" : item.hover_upload_started_at ? "Отправка начата, ответ не подтверждён" : "Не подтверждён"}'
if([regex]::Matches($s,$hoverPattern).Count -ne 1){throw 'JOURNAL_HOVER_LABEL_NOT_UNIQUE'}
$s=[regex]::Replace($s,$hoverPattern,[System.Text.RegularExpressions.MatchEvaluator]{param($m) $hoverReplacement},1)

$note='<small style={{ display: "block", marginTop: 6, opacity: 0.7 }}>Записи создают веб-процессы загрузки и восстановления превью. Локальный FotoLab Batch Kit в этот журнал не входит.</small>'
$needle='        </div>' 
$journalHeading=$s.IndexOf('<h3 style={{ margin: 0 }}>')
$descEnd=$s.IndexOf('</p>',$journalHeading)
if($journalHeading -lt 0 -or $descEnd -lt 0){throw 'JOURNAL_DESCRIPTION_NOT_FOUND'}
$insertAt=$descEnd+4
$s=$s.Insert($insertAt,[Environment]::NewLine+'          '+$note)

$stamp=Get-Date -Format 'yyyyMMddHHmmss'
Copy-Item $p ($p+'.pre-journal-ui-'+$stamp+'.bak')
[IO.File]::WriteAllText($p,$s,[Text.UTF8Encoding]::new($false))
'JOURNAL_UI=UPDATED'
'BACKUP='+$stamp
