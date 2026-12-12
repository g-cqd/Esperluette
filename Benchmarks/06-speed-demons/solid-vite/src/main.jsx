import { createSignal, For } from "solid-js";
import { render } from "solid-js/web";

function App() {
  const [tasks, setTasks] = createSignal([]);
  window.__benchSetTasksSync = setTasks;
  return (
    <main>
      <div id="task-list">
        <For each={tasks()}>
          {(t) => (
            <div class="row">
              <span>{t.id}</span>
              <span>{t.title}</span>
              <span class={`pill ${t.status === "DONE" ? "done" : "open"}`}>{t.status}</span>
              <button type="button">Toggle</button>
            </div>
          )}
        </For>
      </div>
    </main>
  );
}
render(() => <App />, document.getElementById("root"));
