import { useState, useMemo } from "react";
import { flushSync } from "react-dom";
import "./style.css";

const INITIAL = [
  { id: "T-101", title: "Verify CSP and Trusted Types headers", status: "DONE" },
  { id: "T-102", title: "Stream async status summary without blocking TTFB", status: "OPEN" },
  { id: "T-103", title: "Update task rows with keyed LiveList instead of innerHTML", status: "OPEN" },
];

export default function App() {
  const [tasks, setTasks] = useState(INITIAL);
  const [title, setTitle] = useState("");
  const openCount = useMemo(() => tasks.filter((t) => t.status === "OPEN").length, [tasks]);
  const doneCount = tasks.length - openCount;

  if (typeof window !== "undefined") {
    window.__benchSetTasksSync = (next) => flushSync(() => setTasks(next));
  }

  function onSubmit(e) {
    e.preventDefault();
    const trimmed = title.trim();
    if (!trimmed) return;
    setTasks((prev) => [{ id: `T-${104 + prev.length}`, title: trimmed, status: "OPEN" }, ...prev]);
    setTitle("");
  }

  function onToggle(id) {
    setTasks((prev) => prev.map((t) => (t.id === id ? { ...t, status: t.status === "DONE" ? "OPEN" : "DONE" } : t)));
  }

  return (
    <main className="shell">
      <header className="head">
        <h1>Task Board</h1>
        <span className={`badge ${openCount > 0 ? "alert" : ""}`}>{openCount > 0 ? `${openCount} open` : "All clear"}</span>
      </header>
      <section className="metrics">
        <div className="stat"><div>Open</div><strong>{openCount}</strong></div>
        <div className="stat"><div>Done</div><strong>{doneCount}</strong></div>
        <div className="stat"><div>Total</div><strong>{tasks.length}</strong></div>
      </section>
      <section className="card">
        <form className="form" onSubmit={onSubmit}>
          <input className="input" value={title} onChange={(e) => setTitle(e.target.value)} placeholder="Add a task..." />
          <button className="btn" type="submit">Add Task</button>
        </form>
        <div id="task-list">
          {tasks.map((t) => (
            <div className="row" key={t.id}>
              <span>{t.id}</span>
              <span>{t.title}</span>
              <span className={`pill ${t.status === "DONE" ? "done" : "open"}`}>{t.status}</span>
              <button className="btn" type="button" onClick={() => onToggle(t.id)}>Toggle</button>
            </div>
          ))}
        </div>
      </section>
    </main>
  );
}
