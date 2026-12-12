<script>
  import { flushSync } from "svelte";
  let tasks = $state([]);
  window.__benchSetTasksSync = (next) => flushSync(() => { tasks = next; });
</script>
<main>
  <div id="task-list">
    {#each tasks as t (t.id)}
      <div class="row">
        <span>{t.id}</span>
        <span>{t.title}</span>
        <span class="pill {t.status === 'DONE' ? 'done' : 'open'}">{t.status}</span>
        <button type="button">Toggle</button>
      </div>
    {/each}
  </div>
</main>
