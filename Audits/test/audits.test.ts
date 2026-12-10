import { describe, expect, test } from "bun:test";
import path from "node:path";
import vm from "node:vm";
import { allGroups, suiteMetadata } from "../src/index.ts";
import { buildAllPayloads, evaluateThroughWebKitWrapper, serializeForWebKit, validatePayload } from "../scripts/build.ts";
import type { WebInspectorAuditGlobal } from "../src/types.ts";

const rootDir = path.resolve(import.meta.dir, "..");
const distDir = path.join(rootDir, "dist");

describe("Safari Web Inspector Audit Framework (@esperluette/audits)", () => {
    test("builds and validates all 8 payloads through WebKit's exact template-literal eval wrapper", () => {
        const payloads = buildAllPayloads();
        expect(payloads.size).toBe(allGroups.length + 1);
        const full = payloads.get(suiteMetadata.fileName);
        expect(full).toBeDefined();
        const total = validatePayload(full!, full!.name);
        expect(total).toBe(118);
    });

    test("WebKit backslash & ${ escaping round-trips regexes, quotes, and unicode escapes cleanly", () => {
        const probe = () => {
            const urlRe = /^https?:\/\//i;
            const unicodeRe = /[^\p{L}\p{N}]+/gu;
            const quoted = "a\"b'c\\d\ne";
            return {
                urlOk: urlRe.test("https://gcqd.fr/"),
                norm: "Hello, World! 42".replace(unicodeRe, " ").trim(),
                quoted
            };
        };
        const serialized = serializeForWebKit(probe);
        const fn = evaluateThroughWebKitWrapper(serialized) as () => { urlOk: boolean; norm: string; quoted: string };
        const result = fn();
        expect(result.urlOk).toBe(true);
        expect(result.norm).toBe("Hello World 42");
        expect(result.quoted).toBe("a\"b'c\\d\ne");
    });

    test("setupFunction installs WebInspectorAudit.H helpers and unit-checks core algorithms", () => {
        const serializedSetup = serializeForWebKit(suiteMetadata.setup);
        const escapedTicks = serializedSetup.replace(/`/g, "\\`");
        const wrapper = `(function(WebInspectorAudit) { "use strict"; return eval(\`(${escapedTicks})\`)(WebInspectorAudit); })`;
        const auditGlobal: Partial<WebInspectorAuditGlobal> = { Version: 4 };
        const sandbox = {
            location: { hostname: "gcqd.fr", protocol: "https:", href: "https://gcqd.fr/" }
        };
        const runner = new vm.Script(wrapper).runInNewContext(sandbox) as (a: Partial<WebInspectorAuditGlobal>) => void;
        runner(auditGlobal);

        const H = auditGlobal.H!;
        expect(H).toBeDefined();
        expect(H._v).toBe(2);

        // WCAG 2.1 contrast math: pure black on pure white = 21:1, identical colors = 1:1
        expect(H.contrastRatio([0, 0, 0, 1], [255, 255, 255, 1])).toBeCloseTo(21, 2);
        expect(H.contrastRatio([120, 120, 120, 1], [120, 120, 120, 1])).toBeCloseTo(1, 2);
        // Alpha compositing over white: 50% black over white = rgb(127.5, 127.5, 127.5) ≈ 3.95:1
        expect(H.contrastRatio([0, 0, 0, 0.5], [255, 255, 255, 1])).toBeGreaterThan(3.9);
        expect(H.contrastRatio([0, 0, 0, 0.5], [255, 255, 255, 1])).toBeLessThan(4.05);

        // BCP 47 language validation
        expect(H.isBCP47("en")).toBe(true);
        expect(H.isBCP47("fr-FR")).toBe(true);
        expect(H.isBCP47("zh-Hans-CN")).toBe(true);
        expect(H.isBCP47("1234")).toBe(false);
        expect(H.isBCP47("")).toBe(false);

        // WCAG 2.5.3 alphanumeric normalization
        expect(H.normalizeAlphaNum("More writing →")).toBe("more writing");
        expect(H.normalizeAlphaNum("Plus d’écrits — les 13 articles")).toBe("plus d écrits les 13 articles");

        // CSP directive parser
        const parsed = H.parseCsp("default-src 'none'; script-src 'sha256-abc='; require-trusted-types-for 'script'");
        expect(parsed["default-src"]).toEqual(["'none'"]);
        expect(parsed["script-src"]).toEqual(["'sha256-abc='"]);
        expect(parsed["require-trusted-types-for"]).toEqual(["'script'"]);
        expect(H.isLocalhost()).toBe(false);
    });

    test("committed dist/*.audit files match buildAllPayloads() byte-for-byte", async () => {
        const payloads = buildAllPayloads();
        for (const [fileName, payload] of payloads) {
            const expected = JSON.stringify(payload, null, 2) + "\n";
            const actual = await Bun.file(path.join(distDir, fileName)).text();
            expect(actual).toBe(expected);
        }
    });

    test("source discipline: zero var declarations, zero console.log, zero any types, zero duplicate test names", async () => {
        const glob = new Bun.Glob("src/**/*.ts");
        const seenNames = new Set<string>();
        for (const group of allGroups) {
            for (const tc of group.tests) {
                expect(seenNames.has(tc.name)).toBe(false);
                seenNames.add(tc.name);
                expect(tc.description.trim().length).toBeGreaterThan(15);
            }
        }
        for await (const relPath of glob.scan({ cwd: rootDir })) {
            const text = await Bun.file(path.join(rootDir, relPath)).text();
            expect(/\bvar\s+/.test(text)).toBe(false);
            expect(/\bconsole\.log\(/.test(text)).toBe(false);
            expect(/:\s*any\b/.test(text)).toBe(false);
        }
    });
});
