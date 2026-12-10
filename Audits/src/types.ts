export type AuditLevel = "pass" | "warn" | "fail" | "error" | "unsupported";

export interface AuditResult {
    readonly level: AuditLevel;
    readonly domNodes?: readonly Element[];
    readonly domAttributes?: readonly string[];
    readonly [key: string]: unknown;
}

export interface FetchSnapshot {
    readonly ok: boolean;
    readonly status: number;
    readonly url: string;
    readonly headers: Readonly<Record<string, string>>;
    readonly text: string;
    readonly error?: string;
}

export interface CssSource {
    readonly name: string;
    readonly text: string;
}

export interface AccessibilityProps {
    readonly role: string | null;
    readonly label: string;
    readonly hidden: boolean;
}

export type RgbaColor = readonly [number, number, number, number];

export interface AuditHelpers {
    readonly _v: number;
    hasNativeAX(): boolean;
    isHiddenByCSS(el: Element | null): boolean;
    isHiddenFromAT(el: Element | null): boolean;
    isVisuallyRendered(el: Element | null): boolean;
    isSrOnly(el: Element | null): boolean;
    computeRole(el: Element | null): string | null;
    getElementsByRole(role: string): Element[];
    visibleText(node: Node | null): string;
    accessibleName(el: Element | null): string;
    getAXProps(el: Element | null): AccessibilityProps;
    normalizeAlphaNum(str: string): string;
    parseColor(str: string): RgbaColor | null;
    effectiveBackground(el: Element | null): RgbaColor | null;
    contrastRatio(fg: RgbaColor, bg: RgbaColor): number;
    isBCP47(tag: string | null | undefined): boolean;
    isLocalhost(): boolean;
    parseCsp(header: string): Record<string, string[]>;
    executableScripts(): HTMLScriptElement[];
    fetchCached(
        url: string,
        opts?: { method?: string; headers?: Record<string, string> }
    ): Promise<FetchSnapshot>;
    pageResponse(): Promise<FetchSnapshot>;
    allCssSources(): Promise<CssSource[]>;
    allCssText(): Promise<string>;
    sha256Base64(text: string): Promise<string | null>;
    selectorHint(el: Element | null): string;
}

export interface WebInspectorAuditGlobal {
    readonly Version?: number;
    readonly Accessibility?: {
        getComputedProperties(node: Node): AccessibilityProps | null;
        getElementsByComputedRole(role: string): Element[];
    };
    H: AuditHelpers;
}

declare global {
    const WebInspectorAudit: WebInspectorAuditGlobal;
}

export type AuditTestFn = () => AuditResult | Promise<AuditResult>;

export interface AuditTestCaseSpec {
    readonly name: string;
    readonly description: string;
    readonly supports: number;
    readonly test: AuditTestFn;
}

export interface AuditGroupSpec {
    readonly name: string;
    readonly fileName: string;
    readonly description: string;
    readonly supports: number;
    readonly tests: readonly AuditTestCaseSpec[];
}
