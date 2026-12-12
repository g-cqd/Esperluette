import { useRef } from "react";
import { flushSync } from "react-dom";
import { useVirtualizer } from "@tanstack/react-virtual";

const COUNT = 100_000;
const ITEMS = Array.from({ length: COUNT }, (_, i) => ({
  id: `ROW-${String(i).padStart(6, "0")}`,
  title: `Event log entry #${i} · shard-${i % 16}`,
  status: i % 5 === 0 ? "WARN" : "OK",
}));

export default function App() {
  const parentRef = useRef(null);
  const virtualizer = useVirtualizer({
    count: COUNT,
    getScrollElement: () => parentRef.current,
    estimateSize: () => 36,
    overscan: 6,
  });

  if (typeof window !== "undefined") {
    window.__scrollToY = (y) => {
      parentRef.current.scrollTop = y;
      flushSync(() => {
        parentRef.current.dispatchEvent(new Event("scroll"));
      });
    };
  }

  return (
    <div ref={parentRef} id="viewport" style={{ height: 560, overflow: "auto", position: "relative", border: "1px solid #333", fontFamily: "system-ui" }}>
      <div style={{ height: virtualizer.getTotalSize(), position: "relative" }}>
        {virtualizer.getVirtualItems().map((v) => {
          const item = ITEMS[v.index];
          return (
            <div
              key={v.key}
              className="v-row"
              style={{
                position: "absolute", top: 0, left: 0, right: 0, height: 36,
                transform: `translate3d(0,${v.start}px,0)`,
                display: "grid", gridTemplateColumns: "110px 1fr 70px", alignItems: "center", padding: "0 12px", borderBottom: "1px solid #222",
              }}
            >
              <span>{item.id}</span>
              <span>{item.title}</span>
              <span>{item.status}</span>
            </div>
          );
        })}
      </div>
    </div>
  );
}
