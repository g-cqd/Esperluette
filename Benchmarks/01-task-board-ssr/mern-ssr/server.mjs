import express from "express";
import React from "react";
import { renderToString } from "react-dom/server";

const app = express();
const tasks = [
  { id: "T-101", title: "Verify CSP and Trusted Types headers", status: "DONE" },
  { id: "T-102", title: "Stream async status summary without blocking TTFB", status: "OPEN" },
  { id: "T-103", title: "Update task rows with keyed LiveList instead of innerHTML", status: "OPEN" },
];

function BoardView({ items }) {
  const openCount = items.filter((t) => t.status === "OPEN").length;
  const doneCount = items.length - openCount;
  return React.createElement(
    "main", { className: "shell" },
    React.createElement("header", { className: "head" },
      React.createElement("h1", null, "Task Board"),
      React.createElement("span", { className: "badge" }, `${openCount} open`)
    ),
    React.createElement("section", { className: "metrics" },
      React.createElement("div", null, "Open: ", openCount),
      React.createElement("div", null, "Done: ", doneCount),
      React.createElement("div", null, "Total: ", items.length)
    ),
    React.createElement("section", { id: "task-list" },
      items.map((t) =>
        React.createElement("div", { key: t.id, className: "row" },
          React.createElement("span", null, t.id),
          React.createElement("span", null, t.title),
          React.createElement("span", null, t.status)
        )
      )
    )
  );
}

app.get("/", (_req, res) => {
  const html = renderToString(React.createElement(BoardView, { items: tasks }));
  res.setHeader("Content-Type", "text/html; charset=utf-8");
  res.send(`<!doctype html><html lang="en"><head><meta charset="utf-8"><title>MERN SSR Board</title></head><body><div id="root">${html}</div><script id="__state" type="application/json">${JSON.stringify(tasks)}</script></body></html>`);
});

const port = Number(process.env.PORT || 8901);
app.listen(port, "127.0.0.1", () => console.log(`MERN_SSR_READY http://127.0.0.1:${port}/`));
