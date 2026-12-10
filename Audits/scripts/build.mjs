#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";
import { allGroups, suiteMetadata } from "../src/index.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, "..");
const distDir = path.join(rootDir, "dist");

// WebKit's InspectorAuditAgent::run() interpolates `setup` and `test` RAW inside a JS template
// literal: `eval(\`(\${src.replace(/`/g, "\\`")})\`)(WebInspectorAudit)` WITHOUT escaping `\` or
// `\${`. Doubling backslashes and escaping `\${` here guarantees the string received by `eval()`
// inside Safari Web Inspector is bit-for-bit identical to the source function.
function serializeFn(fn) {
    return fn.toString().replace(/\\/g, "\\\\").replace(/\$\{/g, "\\${");
}

function webkitExactWrapper(src) {
    const escapedBackticks = src.replace(/`/g, "\\`");
    return `(function(WebInspectorAudit) { "use strict"; return eval(\`(${escapedBackticks})\`); })`;
}

function validateWebKitExecution(src, label) {
    const wrapper = webkitExactWrapper(src);
    // 1. Verify outer template-literal wrapper parses cleanly
    const script = new vm.Script(wrapper);
    // 2. Run outer wrapper to evaluate the inner `eval(...)` and verify it returns a function
    const fnFactory = script.runInNewContext({});
    const innerFn = fnFactory({});
    if (typeof innerFn !== "function") {
        throw new Error(`${label}: evaluated audit source did not return a function`);
    }
}

function buildTestCase(tc) {
    return {
        type: "test-case",
        name: tc.name,
        description: tc.description,
        supports: tc.supports ?? 1,
        test: serializeFn(tc.test)
    };
}

function buildTestGroup(group, includeSetup) {
    const out = {
        type: "test-group",
        name: group.name,
        description: group.description,
        supports: group.supports ?? 1
    };
    if (includeSetup) {
        out.setup = serializeFn(suiteMetadata.setup);
    }
    out.tests = group.tests.map(buildTestCase);
    return out;
}

function validateNode(node, pathLabel) {
    if (!node || typeof node !== "object") {
        throw new Error(`${pathLabel}: node is not an object`);
    }
    if (node.type !== "test-group" && node.type !== "test-case") {
        throw new Error(`${pathLabel}: invalid type "${node.type}"`);
    }
    if (typeof node.name !== "string" || !node.name.trim()) {
        throw new Error(`${pathLabel}: missing name`);
    }
    if (typeof node.supports !== "number" || !Number.isInteger(node.supports) || node.supports < 1) {
        throw new Error(`${pathLabel}: invalid supports ${node.supports}`);
    }
    if (node.setup !== undefined) {
        if (typeof node.setup !== "string" || !node.setup.trim()) {
            throw new Error(`${pathLabel}: invalid setup`);
        }
        if (node.setup.includes("`")) {
            throw new Error(`${pathLabel}: setup contains backtick (\`), avoid template literals`);
        }
        validateWebKitExecution(node.setup, `${pathLabel} [setup]`);
    }
    if (node.type === "test-case") {
        if (typeof node.test !== "string" || !node.test.trim()) {
            throw new Error(`${pathLabel}: missing test function string`);
        }
        if (node.test.includes("`")) {
            throw new Error(`${pathLabel}: test "${node.name}" contains backtick (\`), avoid template literals`);
        }
        validateWebKitExecution(node.test, `${pathLabel}`);
        return 1;
    }
    if (!Array.isArray(node.tests) || node.tests.length === 0) {
        throw new Error(`${pathLabel}: test-group has empty tests array`);
    }
    let count = 0;
    const seen = new Set();
    for (const child of node.tests) {
        if (seen.has(child.name)) {
            throw new Error(`${pathLabel}: duplicate test name "${child.name}"`);
        }
        seen.add(child.name);
        count += validateNode(child, `${pathLabel} > ${child.name}`);
    }
    return count;
}

fs.mkdirSync(distDir, { recursive: true });

// 1. Build unified full suite
const fullSuite = {
    type: "test-group",
    name: suiteMetadata.name,
    description: suiteMetadata.description,
    supports: suiteMetadata.supports,
    setup: serializeFn(suiteMetadata.setup),
    tests: allGroups.map((g) => buildTestGroup(g, false))
};
const totalTests = validateNode(fullSuite, fullSuite.name);
const fullSuitePath = path.join(distDir, suiteMetadata.fileName);
fs.writeFileSync(fullSuitePath, JSON.stringify(fullSuite, null, 2) + "\n", "utf8");

// 2. Build standalone category .audit files (each self-contained with root setup)
const summary = [
    { file: suiteMetadata.fileName, groups: allGroups.length, tests: totalTests, bytes: fs.statSync(fullSuitePath).size }
];
for (const group of allGroups) {
    const standalone = buildTestGroup(group, true);
    const count = validateNode(standalone, group.name);
    const outPath = path.join(distDir, group.fileName);
    fs.writeFileSync(outPath, JSON.stringify(standalone, null, 2) + "\n", "utf8");
    summary.push({ file: group.fileName, groups: 1, tests: count, bytes: fs.statSync(outPath).size });
}

console.log(`Built ${summary.length} Safari .audit files (${allGroups.length} groups, ${totalTests} unique checks):`);
for (const row of summary) {
    console.log(`  - dist/${row.file.padEnd(32)} ${String(row.tests).padStart(2)} tests  ${(row.bytes / 1024).toFixed(1).padStart(5)} KiB`);
}
