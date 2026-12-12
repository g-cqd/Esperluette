import React, { useMemo, useState } from "react";
import { flushSync } from "react-dom";
import {
  useReactTable,
  getCoreRowModel,
  getFilteredRowModel,
  getSortedRowModel,
  getPaginationRowModel,
  getFacetedRowModel,
  getFacetedUniqueValues,
  flexRender,
} from "@tanstack/react-table";
import {
  ArrowDown, ArrowRight, ArrowUp, ArrowUpDown,
  Check, CheckCircle2, ChevronLeft, ChevronRight, ChevronsLeft, ChevronsRight,
  Circle, CircleOff, HelpCircle, MoreHorizontal, PlusCircle, SlidersHorizontal, Timer, X,
} from "lucide-react";
import { z } from "zod";
import rawTasks from "../../tasks.json";
import "./styles.css";

const taskSchema = z.object({
  id: z.string(),
  title: z.string(),
  status: z.string(),
  label: z.string(),
  priority: z.string(),
});
const INITIAL_TASKS = z.array(taskSchema).parse(rawTasks);

const STATUSES = [
  { value: "backlog", label: "Backlog", Icon: HelpCircle },
  { value: "todo", label: "Todo", Icon: Circle },
  { value: "in progress", label: "In Progress", Icon: Timer },
  { value: "done", label: "Done", Icon: CheckCircle2 },
  { value: "canceled", label: "Canceled", Icon: CircleOff },
];
const PRIORITIES = [
  { value: "low", label: "Low", Icon: ArrowDown },
  { value: "medium", label: "Medium", Icon: ArrowRight },
  { value: "high", label: "High", Icon: ArrowUp },
];
const LABELS = [
  { value: "bug", label: "Bug" },
  { value: "feature", label: "Feature" },
  { value: "documentation", label: "Documentation" },
];

const statusMap = Object.fromEntries(STATUSES.map((s) => [s.value, s]));
const priorityMap = Object.fromEntries(PRIORITIES.map((p) => [p.value, p]));
const labelMap = Object.fromEntries(LABELS.map((l) => [l.value, l.label]));

export default function App() {
  const [tasks, setTasks] = useState(INITIAL_TASKS);
  const [sorting, setSorting] = useState([]);
  const [columnFilters, setColumnFilters] = useState([]);
  const [columnVisibility, setColumnVisibility] = useState({});
  const [rowSelection, setRowSelection] = useState({});
  const [openMenu, setOpenMenu] = useState(null);
  const [showAdd, setShowAdd] = useState(false);
  const [newTitle, setNewTitle] = useState("");
  const [newLabel, setNewLabel] = useState("feature");
  const [newStatus, setNewStatus] = useState("todo");
  const [newPriority, setNewPriority] = useState("medium");

  const columns = useMemo(() => [
    {
      id: "select",
      header: ({ table }) => (
        <input
          type="checkbox"
          className="checkbox"
          aria-label="Select all"
          checked={table.getIsAllPageRowsSelected()}
          onChange={table.getToggleAllPageRowsSelectedHandler()}
        />
      ),
      cell: ({ row }) => (
        <input
          type="checkbox"
          className="checkbox"
          aria-label={`Select ${row.original.id}`}
          checked={row.getIsSelected()}
          onChange={row.getToggleSelectedHandler()}
        />
      ),
      enableSorting: false,
      enableHiding: false,
    },
    {
      accessorKey: "id",
      header: "Task",
      cell: ({ row }) => row.getValue("id"),
      enableSorting: false,
      enableHiding: false,
    },
    {
      accessorKey: "title",
      header: ({ column }) => (
        <button className="sort-btn" onClick={() => column.toggleSorting(column.getIsSorted() === "asc")}>
          Title <ArrowUpDown />
        </button>
      ),
      cell: ({ row }) => (
        <div className="title-cell">
          <span className="label-badge">{labelMap[row.original.label] || row.original.label}</span>
          <span className="title-text">{row.getValue("title")}</span>
        </div>
      ),
    },
    {
      accessorKey: "status",
      header: ({ column }) => (
        <button className="sort-btn" onClick={() => column.toggleSorting(column.getIsSorted() === "asc")}>
          Status <ArrowUpDown />
        </button>
      ),
      cell: ({ row }) => {
        const s = statusMap[row.getValue("status")];
        const Icon = s?.Icon || Circle;
        return <span className="icon-cell"><Icon className="icon-muted" /><span>{s?.label || row.getValue("status")}</span></span>;
      },
      filterFn: (row, id, value) => !value?.length || value.includes(row.getValue(id)),
    },
    {
      accessorKey: "priority",
      header: ({ column }) => (
        <button className="sort-btn" onClick={() => column.toggleSorting(column.getIsSorted() === "asc")}>
          Priority <ArrowUpDown />
        </button>
      ),
      cell: ({ row }) => {
        const p = priorityMap[row.getValue("priority")];
        const Icon = p?.Icon || ArrowRight;
        return <span className="icon-cell"><Icon className="icon-muted" /><span>{p?.label || row.getValue("priority")}</span></span>;
      },
      filterFn: (row, id, value) => !value?.length || value.includes(row.getValue(id)),
    },
    {
      id: "actions",
      enableHiding: false,
      cell: ({ row }) => {
        const t = row.original;
        const menuKey = `row-${t.id}`;
        return (
          <div className="popover-wrap">
            <button
              className="btn btn-ghost btn-icon"
              aria-label="Open menu"
              onClick={() => setOpenMenu(openMenu === menuKey ? null : menuKey)}
            >
              <MoreHorizontal />
            </button>
            {openMenu === menuKey && (
              <div className="popover popover-right">
                <button className="pop-item" onClick={() => {
                  const copy = { ...t, id: `TASK-${Math.floor(1000 + Math.random() * 8999)}` };
                  setTasks((prev) => [copy, ...prev]);
                  setOpenMenu(null);
                }}>Make a copy</button>
                <button className="pop-item" onClick={() => {
                  const next = t.status === "done" ? "todo" : "done";
                  setTasks((prev) => prev.map((x) => x.id === t.id ? { ...x, status: next } : x));
                  setOpenMenu(null);
                }}>{t.status === "done" ? "Mark Todo" : "Mark Done"}</button>
                <div className="pop-sep" />
                <button className="pop-item pop-danger" onClick={() => {
                  setTasks((prev) => prev.filter((x) => x.id !== t.id));
                  setOpenMenu(null);
                }}>Delete</button>
              </div>
            )}
          </div>
        );
      },
    },
  ], [openMenu]);

  const table = useReactTable({
    data: tasks,
    columns,
    state: { sorting, columnFilters, columnVisibility, rowSelection },
    enableRowSelection: true,
    onSortingChange: setSorting,
    onColumnFiltersChange: setColumnFilters,
    onColumnVisibilityChange: setColumnVisibility,
    onRowSelectionChange: setRowSelection,
    getCoreRowModel: getCoreRowModel(),
    getFilteredRowModel: getFilteredRowModel(),
    getSortedRowModel: getSortedRowModel(),
    getPaginationRowModel: getPaginationRowModel(),
    getFacetedRowModel: getFacetedRowModel(),
    getFacetedUniqueValues: getFacetedUniqueValues(),
    initialState: { pagination: { pageSize: 10 } },
  });

  // Expose deterministic benchmark hooks
  if (typeof window !== "undefined") {
    window.__bench = {
      setSearch: (q) => flushSync(() => table.getColumn("title")?.setFilterValue(q)),
      setStatus: (vals) => flushSync(() => table.getColumn("status")?.setFilterValue(vals.length ? vals : undefined)),
      setPageSize: (n) => flushSync(() => table.setPageSize(n)),
      sortTitle: () => flushSync(() => table.getColumn("title")?.toggleSorting(false)),
      reset: () => flushSync(() => { table.resetColumnFilters(); table.resetSorting(); table.setPageSize(10); }),
    };
  }

  const statusCol = table.getColumn("status");
  const priorityCol = table.getColumn("priority");
  const statusFacets = statusCol?.getFacetedUniqueValues();
  const priorityFacets = priorityCol?.getFacetedUniqueValues();
  const selectedStatuses = statusCol?.getFilterValue() || [];
  const selectedPriorities = priorityCol?.getFilterValue() || [];
  const isFiltered = columnFilters.length > 0;

  function toggleFacet(col, current, value) {
    const set = new Set(current);
    if (set.has(value)) set.delete(value); else set.add(value);
    const next = Array.from(set);
    col?.setFilterValue(next.length ? next : undefined);
  }

  function handleAdd(e) {
    e.preventDefault();
    const trimmed = newTitle.trim();
    if (!trimmed) return;
    setTasks((prev) => [
      { id: `TASK-${Math.floor(1000 + Math.random() * 8999)}`, title: trimmed, status: newStatus, label: newLabel, priority: newPriority },
      ...prev,
    ]);
    setNewTitle("");
    setShowAdd(false);
  }

  return (
    <div className="page">
      <header className="header">
        <div className="title-group">
          <h2>Welcome back!</h2>
          <p>Here&apos;s a list of your tasks for this month.</p>
        </div>
        <div className="avatar" title="shadcn">CN</div>
      </header>

      <div className="toolbar">
        <div className="toolbar-left">
          <input
            id="filter-input"
            className="input"
            placeholder="Filter tasks..."
            value={(table.getColumn("title")?.getFilterValue()) ?? ""}
            onChange={(e) => table.getColumn("title")?.setFilterValue(e.target.value)}
          />

          <div className="popover-wrap">
            <button id="btn-status-filter" className="btn btn-dashed" onClick={() => setOpenMenu(openMenu === "status" ? null : "status")}>
              <PlusCircle /> Status
              {selectedStatuses.length > 0 && (
                <>
                  <span className="badge-sep" />
                  {selectedStatuses.length > 2
                    ? <span className="filter-chip">{selectedStatuses.length} selected</span>
                    : selectedStatuses.map((v) => <span key={v} className="filter-chip">{statusMap[v]?.label || v}</span>)}
                </>
              )}
            </button>
            {openMenu === "status" && (
              <div className="popover">
                {STATUSES.map(({ value, label, Icon }) => {
                  const checked = selectedStatuses.includes(value);
                  return (
                    <button key={value} className="pop-item" onClick={() => toggleFacet(statusCol, selectedStatuses, value)}>
                      <span style={{ width: 15, display: "inline-flex" }}>{checked ? <Check /> : null}</span>
                      <Icon className="icon-muted" />
                      <span>{label}</span>
                      <span className="pop-count">{statusFacets?.get(value) || 0}</span>
                    </button>
                  );
                })}
              </div>
            )}
          </div>

          <div className="popover-wrap">
            <button id="btn-priority-filter" className="btn btn-dashed" onClick={() => setOpenMenu(openMenu === "priority" ? null : "priority")}>
              <PlusCircle /> Priority
              {selectedPriorities.length > 0 && (
                <>
                  <span className="badge-sep" />
                  {selectedPriorities.map((v) => <span key={v} className="filter-chip">{priorityMap[v]?.label || v}</span>)}
                </>
              )}
            </button>
            {openMenu === "priority" && (
              <div className="popover">
                {PRIORITIES.map(({ value, label, Icon }) => {
                  const checked = selectedPriorities.includes(value);
                  return (
                    <button key={value} className="pop-item" onClick={() => toggleFacet(priorityCol, selectedPriorities, value)}>
                      <span style={{ width: 15, display: "inline-flex" }}>{checked ? <Check /> : null}</span>
                      <Icon className="icon-muted" />
                      <span>{label}</span>
                      <span className="pop-count">{priorityFacets?.get(value) || 0}</span>
                    </button>
                  );
                })}
              </div>
            )}
          </div>

          {isFiltered && (
            <button id="btn-reset" className="btn btn-ghost" onClick={() => table.resetColumnFilters()}>
              Reset <X />
            </button>
          )}
        </div>

        <div className="toolbar-right">
          <div className="popover-wrap">
            <button id="btn-view" className="btn" onClick={() => setOpenMenu(openMenu === "view" ? null : "view")}>
              <SlidersHorizontal /> View
            </button>
            {openMenu === "view" && (
              <div className="popover popover-right">
                {table.getAllColumns().filter((c) => c.getCanHide()).map((col) => (
                  <button key={col.id} className="pop-item" onClick={() => col.toggleVisibility(!col.getIsVisible())}>
                    <span style={{ width: 15, display: "inline-flex" }}>{col.getIsVisible() ? <Check /> : null}</span>
                    <span style={{ textTransform: "capitalize" }}>{col.id}</span>
                  </button>
                ))}
              </div>
            )}
          </div>
          <button id="btn-add-task" className="btn btn-primary" onClick={() => setShowAdd(true)}>Add Task</button>
        </div>
      </div>

      <div className="table-wrap">
        <table>
          <thead>
            {table.getHeaderGroups().map((hg) => (
              <tr key={hg.id}>
                {hg.headers.map((header) => {
                  const cls = header.id === "select" ? "col-check" : header.id === "id" ? "col-id" : header.id === "status" ? "col-status" : header.id === "priority" ? "col-priority" : header.id === "actions" ? "col-actions" : "";
                  return (
                    <th key={header.id} className={cls}>
                      {header.isPlaceholder ? null : flexRender(header.column.columnDef.header, header.getContext())}
                    </th>
                  );
                })}
              </tr>
            ))}
          </thead>
          <tbody id="tasks-tbody">
            {table.getRowModel().rows.length ? table.getRowModel().rows.map((row) => (
              <tr key={row.id} className={row.getIsSelected() ? "selected" : ""}>
                {row.getVisibleCells().map((cell) => {
                  const cls = cell.column.id === "select" ? "col-check" : cell.column.id === "id" ? "col-id" : cell.column.id === "status" ? "col-status" : cell.column.id === "priority" ? "col-priority" : cell.column.id === "actions" ? "col-actions" : "";
                  return <td key={cell.id} className={cls}>{flexRender(cell.column.columnDef.cell, cell.getContext())}</td>;
                })}
              </tr>
            )) : (
              <tr><td colSpan={6} className="empty-row">No results.</td></tr>
            )}
          </tbody>
        </table>
      </div>

      <footer className="footer">
        <div className="footer-left" id="selection-summary">
          {table.getFilteredSelectedRowModel().rows.length} of {table.getFilteredRowModel().rows.length} row(s) selected.
        </div>
        <div className="footer-right">
          <div className="page-size">
            <span>Rows per page</span>
            <select
              id="page-size-select"
              className="select"
              value={table.getState().pagination.pageSize}
              onChange={(e) => table.setPageSize(Number(e.target.value))}
            >
              {[10, 20, 25, 30, 40, 50].map((s) => <option key={s} value={s}>{s}</option>)}
            </select>
          </div>
          <div className="page-ind" id="page-indicator">
            Page {table.getState().pagination.pageIndex + 1} of {Math.max(1, table.getPageCount())}
          </div>
          <div className="pager">
            <button className="btn btn-icon" aria-label="First page" disabled={!table.getCanPreviousPage()} onClick={() => table.setPageIndex(0)}><ChevronsLeft /></button>
            <button className="btn btn-icon" aria-label="Previous page" disabled={!table.getCanPreviousPage()} onClick={() => table.previousPage()}><ChevronLeft /></button>
            <button className="btn btn-icon" aria-label="Next page" disabled={!table.getCanNextPage()} onClick={() => table.nextPage()}><ChevronRight /></button>
            <button className="btn btn-icon" aria-label="Last page" disabled={!table.getCanNextPage()} onClick={() => table.setPageIndex(table.getPageCount() - 1)}><ChevronsRight /></button>
          </div>
        </div>
      </footer>

      {showAdd && (
        <div className="modal-backdrop" onClick={() => setShowAdd(false)}>
          <form className="modal" onClick={(e) => e.stopPropagation()} onSubmit={handleAdd}>
            <h3>Add Task</h3>
            <label className="modal-field">
              <span>Title</span>
              <input className="input" value={newTitle} onChange={(e) => setNewTitle(e.target.value)} placeholder="Describe the task..." autoFocus />
            </label>
            <label className="modal-field">
              <span>Label</span>
              <select className="select" value={newLabel} onChange={(e) => setNewLabel(e.target.value)}>
                {LABELS.map((l) => <option key={l.value} value={l.value}>{l.label}</option>)}
              </select>
            </label>
            <label className="modal-field">
              <span>Status</span>
              <select className="select" value={newStatus} onChange={(e) => setNewStatus(e.target.value)}>
                {STATUSES.map((s) => <option key={s.value} value={s.value}>{s.label}</option>)}
              </select>
            </label>
            <label className="modal-field">
              <span>Priority</span>
              <select className="select" value={newPriority} onChange={(e) => setNewPriority(e.target.value)}>
                {PRIORITIES.map((p) => <option key={p.value} value={p.value}>{p.label}</option>)}
              </select>
            </label>
            <div className="modal-actions">
              <button type="button" className="btn" onClick={() => setShowAdd(false)}>Cancel</button>
              <button type="submit" className="btn btn-primary">Create Task</button>
            </div>
          </form>
        </div>
      )}
    </div>
  );
}
