#!/usr/bin/env bun
import { mkdirSync } from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { allGroups, suiteMetadata } from "../src/index.ts";
import type { AuditGroupSpec, AuditTestCaseSpec } from "../src/types.ts";

export interface SerializedTestCase {
    readonly type: "test-case";
    readonly name: string;
    readonly description: string;
    readonly supports: number;
    readonly test: string;
}

export interface SerializedTestGroup {
    readonly type: "test-group";
    readonly name: string;
    readonly description: string;
    readonly supports: number;
    readonly setup?: string;
    readonly tests: readonly (SerializedTestGroup | SerializedTestCase)[];
}

/**
 * WebKit's `InspectorAuditAgent::run` interpolates `setup` and `test` raw inside a JS template
 * literal (`eval(\`(\${src.replace(/`/g, "\\`")})\`)(WebInspectorAudit)`) without escaping `\`
 * or `\${`. Escaping them here guarantees the string received by `eval()` inside Safari Web
 * Inspector is bit-for-bit identical to the compiled JavaScript function.
 */
export function serializeForWebKit(fn: (...args: never[]) => unknown): string {
    return fn.toString().replace(/\\/g, "\\\\").replace(/\$\{/g, "\\${");
}

export function evaluateThroughWebKitWrapper(src: string): unknown {
    const escapedTicks = src.replace(/`/g, "\\`");
    const wrapper = `(function(WebInspectorAudit) { "use strict"; return eval(\`(${escapedTicks})\`); })`;
    const factory = new vm.Script(wrapper).runInNewContext({}) as (audit: Record<string, unknown>) => unknown;
    return factory({});
}

function serializeTestCase(tc: AuditTestCaseSpec): SerializedTestCase {
    return {
        type: "test-case",
        name: tc.name,
        description: tc.description,
        supports: tc.supports,
        test: serializeForWebKit(tc.test)
    };
}

function serializeGroup(group: AuditGroupSpec, includeSetup: boolean): SerializedTestGroup {
    const base = {
        type: "test-group" as const,
        name: group.name,
        description: group.description,
        supports: group.supports
    };
    return includeSetup
        ? { ...base, setup: serializeForWebKit(suiteMetadata.setup), tests: group.tests.map(serializeTestCase) }
        : { ...base, tests: group.tests.map(serializeTestCase) };
}

export function buildAllPayloads(): ReadonlyMap<string, SerializedTestGroup> {
    const out = new Map<string, SerializedTestGroup>();
    const fullSuite: SerializedTestGroup = {
        type: "test-group",
        name: suiteMetadata.name,
        description: suiteMetadata.description,
        supports: suiteMetadata.supports,
        setup: serializeForWebKit(suiteMetadata.setup),
        tests: allGroups.map((g) => serializeGroup(g, false))
    };
    out.set(suiteMetadata.fileName, fullSuite);
    for (const group of allGroups) {
        out.set(group.fileName, serializeGroup(group, true));
    }
    return out;
}

export function validatePayload(node: SerializedTestGroup | SerializedTestCase, label: string): number {
    if (!node.name.trim()) throw new Error(`${label}: empty name`);
    if (!Number.isInteger(node.supports) || node.supports < 1) throw new Error(`${label}: invalid supports`);

    if (node.type === "test-case") {
        if (node.test.includes("`")) throw new Error(`${label}: backtick in test source`);
        const evaluated = evaluateThroughWebKitWrapper(node.test);
        if (typeof evaluated !== "function") throw new Error(`${label}: did not evaluate to a function`);
        return 1;
    }

    if (node.setup !== undefined) {
        if (node.setup.includes("`")) throw new Error(`${label}: backtick in setup source`);
        const evaluated = evaluateThroughWebKitWrapper(node.setup);
        if (typeof evaluated !== "function") throw new Error(`${label}: setup did not evaluate to a function`);
    }

    if (!node.tests.length) throw new Error(`${label}: empty test group`);
    const seen = new Set<string>();
    let total = 0;
    for (const child of node.tests) {
        if (seen.has(child.name)) throw new Error(`${label}: duplicate test name '${child.name}'`);
        seen.add(child.name);
        total += validatePayload(child, `${label} > ${child.name}`);
    }
    return total;
}

if (import.meta.main) {
    const distDir = path.resolve(import.meta.dir, "..", "dist");
    mkdirSync(distDir, { recursive: true });
    const payloads = buildAllPayloads();
    console.log(`Built ${payloads.size} Safari .audit files (${allGroups.length} groups):`);
    for (const [fileName, payload] of payloads) {
        const count = validatePayload(payload, payload.name);
        const json = JSON.stringify(payload, null, 2) + "\n";
        const outPath = path.join(distDir, fileName);
        await Bun.write(outPath, json);
        const kb = (Buffer.byteLength(json, "utf8") / 1024).toFixed(1).padStart(5);
        console.log(`  - dist/${fileName.padEnd(32)} ${String(count).padStart(3)} tests  ${kb} KiB`);
    }
}
