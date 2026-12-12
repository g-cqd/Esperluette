package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"html/template"
	"net/http"
	"os"
	"sync"
	"time"
)

type Task struct {
	ID     string `json:"id"`
	Title  string `json:"title"`
	Status string `json:"status"`
}

type PageData struct {
	Open  int
	Done  int
	Tasks []Task
	JSON  template.JS
}

var tasks = []Task{
	{ID: "T-101", Title: "Verify CSP and Trusted Types headers", Status: "DONE"},
	{ID: "T-102", Title: "Stream async status summary without blocking TTFB", Status: "OPEN"},
	{ID: "T-103", Title: "Update task rows with keyed LiveList instead of innerHTML", Status: "OPEN"},
}

var pageTmpl = template.Must(template.New("board").Parse(`<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Go net/http</title></head><body><main><h1>Task Board</h1><div>{{.Open}} open / {{.Done}} done</div><section>{{range .Tasks}}<div class="row"><span>{{.ID}}</span><span>{{.Title}}</span><span>{{.Status}}</span></div>{{end}}</section></main><script id="__state" type="application/json">{{.JSON}}</script></body></html>`))

func main() {
	port := os.Getenv("PORT")
	if port == "" {
		port = "8963"
	}
	mux := http.NewServeMux()
	mux.HandleFunc("/health", func(w http.ResponseWriter, _ *http.Request) {
		_, _ = w.Write([]byte("ok"))
	})
	mux.HandleFunc("/", func(w http.ResponseWriter, _ *http.Request) {
		open := 0
		for _, t := range tasks {
			if t.Status == "OPEN" {
				open++
			}
		}
		raw, _ := json.Marshal(tasks)
		var buf bytes.Buffer
		_ = pageTmpl.Execute(&buf, PageData{Open: open, Done: len(tasks) - open, Tasks: tasks, JSON: template.JS(raw)})
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = w.Write(buf.Bytes())
	})
	mux.HandleFunc("/stream", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Cache-Control", "no-cache")
		flusher, _ := w.(http.Flusher)
		_, _ = w.Write([]byte(`<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Go Stream</title></head><body><h1>Pulse</h1>`))
		if flusher != nil {
			flusher.Flush()
		}
		delays := []struct {
			ms   int
			name string
		}{{25, "kpi"}, {90, "latency"}, {180, "incidents"}, {320, "audit"}, {480, "forecast"}}
		var mu sync.Mutex
		var wg sync.WaitGroup
		wg.Add(len(delays))
		for _, d := range delays {
			go func(ms int, name string) {
				defer wg.Done()
				time.Sleep(time.Duration(ms) * time.Millisecond)
				chunk := fmt.Sprintf(`<template data-slot="%s"><p>Resolved %s in %dms</p></template>`, name, name, ms)
				mu.Lock()
				_, _ = w.Write([]byte(chunk))
				if flusher != nil {
					flusher.Flush()
				}
				mu.Unlock()
			}(d.ms, d.name)
		}
		wg.Wait()
		_, _ = w.Write([]byte("</body></html>"))
		if flusher != nil {
			flusher.Flush()
		}
	})
	fmt.Printf("GO_HTTP_READY http://127.0.0.1:%s/\n", port)
	_ = http.ListenAndServe("127.0.0.1:"+port, mux)
}
