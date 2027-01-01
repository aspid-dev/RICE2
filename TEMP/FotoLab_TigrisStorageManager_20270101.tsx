import { useCallback, useEffect, useState } from "react";
import type { Session } from "@supabase/supabase-js";
import { RefreshCw, HardDrive } from "lucide-react";

type Kind = "thumb" | "hover";
type ObjectItem = { key: string; bytes?: number | null; lastModified?: string | null };
type Summary = { count: number; bytes: number; latest: string | null };
type State = { thumb: Summary; hover: Summary; updatedAt: string | null };

const emptySummary: Summary = { count: 0, bytes: 0, latest: null };
const emptyState: State = { thumb: emptySummary, hover: emptySummary, updatedAt: null };

function bytesLabel(value: number): string {
  if (value < 1024) return value + " Б";
  if (value < 1024 * 1024) return (value / 1024).toFixed(1) + " КБ";
  if (value < 1024 * 1024 * 1024) return (value / (1024 * 1024)).toFixed(2) + " МБ";
  return (value / (1024 * 1024 * 1024)).toFixed(2) + " ГБ";
}

function dateLabel(value: string | null): string {
  if (!value) return "—";
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? "—" : date.toLocaleString("ru-RU");
}

export default function TigrisStorageManager({ session }: { session: Session }) {
  const [state, setState] = useState<State>(emptyState);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");

  const refresh = useCallback(async () => {
    if (!session.access_token || loading) return;
    setLoading(true);
    setError("");
    try {
      const headers = {
        authorization: "Bearer " + session.access_token,
        apikey: import.meta.env.VITE_SUPABASE_ANON_KEY
      };
      const listKind = async (kind: Kind): Promise<Summary> => {
        let token: string | null = null;
        const seenTokens = new Set<string>();
        const summary: Summary = { count: 0, bytes: 0, latest: null };
        do {
          const query = new URLSearchParams({ kind, action: "list" });
          if (token) query.set("token", token);
          const response = await fetch("/api/storage/tigris?" + query.toString(), {
            method: "GET", headers, cache: "no-store"
          });
          const page = await response.json().catch(() => ({})) as {
            ok?: boolean; error?: string; objects?: ObjectItem[];
            isTruncated?: boolean; nextToken?: string | null;
          };
          if (!response.ok || page.ok !== true) {
            throw new Error(page.error || "Tigris " + kind + " inventory failed (HTTP " + response.status + ")");
          }
          for (const item of page.objects || []) {
            summary.count++;
            if (typeof item.bytes === "number" && Number.isFinite(item.bytes)) summary.bytes += item.bytes;
            if (item.lastModified && (!summary.latest || item.lastModified > summary.latest)) {
              summary.latest = item.lastModified;
            }
          }
          if (page.isTruncated) {
            const next = page.nextToken || "";
            if (!next || seenTokens.has(next)) throw new Error("Tigris pagination token repeated for " + kind);
            seenTokens.add(next);
            token = next;
          } else {
            token = null;
          }
        } while (token);
        return summary;
      };

      const [thumb, hover] = await Promise.all([listKind("thumb"), listKind("hover")]);
      setState({ thumb, hover, updatedAt: new Date().toISOString() });
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Не удалось проверить Tigris.");
    } finally {
      setLoading(false);
    }
  }, [session.access_token, loading]);

  useEffect(() => { void refresh(); }, []);

  return (
    <div className="cms-section-card cms-tigris-inventory">
      <div className="cms-heading-row">
        <h3><HardDrive size={17} style={{ verticalAlign: "-3px", marginRight: 7 }} />Инвентаризация Tigris</h3>
        <button className="cms-secondary" type="button" onClick={() => void refresh()} disabled={loading}>
          <RefreshCw size={15} /> {loading ? "Проверка…" : "Обновить"}
        </button>
      </div>
      <p className="cms-hint">Только чтение: полные списки объектов с учётом пагинации. Эта панель не удаляет и не заменяет файлы.</p>
      {error && <p className="cms-error" role="alert">{error}</p>}
      <div className="cms-tigris-inventory-grid">
        <div>
          <strong>thumb/</strong>
          <span>{state.thumb.count.toLocaleString("ru-RU")} объектов</span>
          <small>{bytesLabel(state.thumb.bytes)}</small>
        </div>
        <div>
          <strong>hover/</strong>
          <span>{state.hover.count.toLocaleString("ru-RU")} объектов</span>
          <small>{bytesLabel(state.hover.bytes)}</small>
        </div>
        <div>
          <strong>Всего</strong>
          <span>{(state.thumb.count + state.hover.count).toLocaleString("ru-RU")} объектов</span>
          <small>{bytesLabel(state.thumb.bytes + state.hover.bytes)}</small>
        </div>
      </div>
      {state.updatedAt && <small className="cms-hint">Инвентаризация обновлена: {dateLabel(state.updatedAt)}. Последние изменения: thumb {dateLabel(state.thumb.latest)}, hover {dateLabel(state.hover.latest)}.</small>}
    </div>
  );
}
