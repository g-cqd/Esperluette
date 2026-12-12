import { component$, useStore, useSignal, $ } from "@builder.io/qwik";

export const App = component$(() => {
  const state = useStore({
    tasks: [
      { id: "T-101", title: "Verify CSP and Trusted Types headers", status: "DONE" },
      { id: "T-102", title: "Stream async status summary without blocking TTFB", status: "OPEN" },
      { id: "T-103", title: "Update task rows with keyed LiveList instead of innerHTML", status: "OPEN" },
    ],
  });
  const title = useSignal("");
  const openCount = state.tasks.filter((t) => t.status === "OPEN").length;
  const doneCount = state.tasks.length - openCount;
  const toggle = $((id) => {
    const item = state.tasks.find((t) => t.id === id);
    if (item) item.status = item.status === "DONE" ? "OPEN" : "DONE";
  });

  return (
    <main>
      <h1>Task Board</h1>
      <p>{openCount} open / {doneCount} done</p>
      <input value={title.value} onInput$={(_, el) => (title.value = el.value)} />
      <div id="task-list">
        {state.tasks.map((t) => (
          <div key={t.id}>
            <span>{t.id}</span> <span>{t.title}</span> <span>{t.status}</span>
            <button onClick$={() => toggle(t.id)}>Toggle</button>
          </div>
        ))}
      </div>
    </main>
  );
});
