import { Undo2 } from "lucide-react";
import { useOps, useUndo } from "#/api/hooks.ts";
import { restoreAttentionMessage } from "#/api/restore.ts";
import { ago, bytes } from "#/lib/format.ts";
import { PageHead } from "#/ui/PageHead.tsx";
import { Loading, Problem } from "#/ui/states.tsx";

const verbs: Record<string, string> = { delete: "Deleted", trash: "Moved to Trash", command: "Ran the tool's cleanup", "empty-trash": "Deleted reviewed Trash items", undo: "Put back" };

export default function Activity() {
  const ops = useOps();
  const undo = useUndo();
  if (ops.error) return <Problem error={ops.error} />;
  if (!ops.data) return <Loading />;
  const list = ops.data.ops ?? [];
  const undone = new Set([...list.filter((o) => o.action === "undo" && o.result === "done" && o.id.startsWith("undo-")).map((o) => o.id.slice(5)), ...undo.restoredIds]);
  return (
    <>
      <PageHead title="Activity" sub="Everything ebb has cleaned, newest first. Items moved to the Trash can be put back until the Trash is emptied." />
      {undo.error && <Problem error={undo.error} />}
      {undo.data?.status === "attention" && <p role="status">{restoreAttentionMessage(undo.data.result)}</p>}
      {list.length === 0 && <p className="empty card">Nothing cleaned yet. Every action ebb takes shows up here.</p>}
      {list.length > 0 && <ul className="ops">
        {list.map((op) => (
          <li key={op.id}>
            <span className="faint">{ago(op.time)}</span>
            <span className={op.result === "done" ? "" : "error"}>{op.result === "done" ? verbs[op.action] ?? op.action : `${op.result}: ${op.error ?? ""}`}{op.logError && <small className="faint" title={op.logError}> · history not saved</small>}</span>
            <span className="num">{op.trashOutcome?.sizeUnestimated ? "Not estimated" : bytes(op.bytes)}</span>
            <span className="mono ellipsis" title={op.retainedPath ? `${op.path}\nRecorded remainder location ${op.retainedPath}` : op.path}>
              {op.path}{op.retainedPath && <><br />Remainder at {op.retainedPath}</>}
            </span>
            {op.trashUrl && op.trashIdentity && op.result === "done" && !undone.has(op.id) && (
              <button className="btn small" disabled={undo.isPending} onClick={() => undo.mutate(op.id)} data-tip="Moves it back from the Trash to where it was.">
                <Undo2 size={13} aria-hidden /> Put back
              </button>
            )}
            {op.trashUrl && !op.trashIdentity && op.result === "done" && !undone.has(op.id) && (
              <span className="faint" title="This older receipt has no file identity. Restore the item in your system file manager.">Restore in Trash</span>
            )}
          </li>
        ))}
      </ul>}
    </>
  );
}
