package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"html/template"
	"io"
	"net/http"
	"os"
)

type UserView struct {
	UID     string
	Plan    string
	Balance string
	Unread  string
	State   template.JS
}

var userTmpl = template.Must(template.New("user").Parse(`<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Personalized · Go</title></head><body><main><div><h1>Welcome back, {{.UID}}</h1><p>Plan: <span>{{.Plan}}</span> · Balance: $<strong>{{.Balance}}</strong> · Unread: {{.Unread}}</p></div></main><script type="application/json" id="__es_state">{{.State}}</script></body></html>`))

func main() {
	port := os.Getenv("PORT")
	if port == "" {
		port = "8983"
	}
	mux := http.NewServeMux()
	mux.HandleFunc("/health", func(w http.ResponseWriter, _ *http.Request) { _, _ = w.Write([]byte("ok")) })
	mux.HandleFunc("/user", func(w http.ResponseWriter, r *http.Request) {
		uid := r.URL.Query().Get("id")
		if uid == "" {
			uid = "u-0"
		}
		plan := r.URL.Query().Get("plan")
		if plan == "" {
			plan = "pro"
		}
		h := 0
		for i := 0; i < len(uid); i++ {
			h = h*31 + int(uid[i])
		}
		if h < 0 {
			h = -h
		}
		bal := fmt.Sprintf("%d.%02d", (h%9000)+100, h%100)
		unread := fmt.Sprintf("%d", h%17)
		state, _ := json.Marshal(map[string]any{"entities": map[string]any{}, "roots": map[string]string{"uid": uid, "plan": plan, "balance": bal}})
		var buf bytes.Buffer
		_ = userTmpl.Execute(&buf, UserView{UID: uid, Plan: plan, Balance: bal, Unread: unread, State: template.JS(state)})
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = w.Write(buf.Bytes())
	})
	mux.HandleFunc("/api/upload", func(w http.ResponseWriter, r *http.Request) {
		hasher := sha256.New()
		n, _ := io.Copy(hasher, r.Body)
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{"bytes": n, "sha256": hex.EncodeToString(hasher.Sum(nil))})
	})
	fmt.Printf("DIVERSE_GO_READY http://127.0.0.1:%s/\n", port)
	_ = http.ListenAndServe("127.0.0.1:"+port, mux)
}
