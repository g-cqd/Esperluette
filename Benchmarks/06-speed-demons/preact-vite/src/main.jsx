import { render } from "preact";
import { useState } from "preact/hooks";

let forceRender;
function App() {
  const [tasks, setTasks] = useState([]);
  forceRender = setTasks;
  return (
    <main>
      <div id="task-list">
        {tasks.map((t) => (
          <div class="row" key={t.id}>
            <span>{t.id}</span>
            <span>{t.title}</span>
            <span class={`pill ${t.status === "DONE" ? "done" : "open"}`}>{t.status}</span>
            <button type="button">Toggle</button>
          </div>
        ))}
      </div>
    </main>
  );
}
const root = document.getElementById("root");
render(<App />, root);
window.__benchSetTasksSync = (next) => {
  forceRender(next);
  // Preact flushes via microtask; benchmark awaits microtask before measuring offsetHeight
};
