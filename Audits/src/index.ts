import { setupFunction } from "./setup.ts";
import { htmlW3CGroup } from "./groups/html-w3c.ts";
import { accessibilityGroup } from "./groups/accessibility.ts";
import { performanceGroup } from "./groups/performance.ts";
import { securityBestPracticesGroup } from "./groups/security-best-practices.ts";
import { seoStructuredDataGroup } from "./groups/seo-structured-data.ts";
import { agenticWebGroup } from "./groups/agentic-web.ts";
import { cssDesignQualityGroup } from "./groups/css-design-quality.ts";
import type { AuditGroupSpec } from "./types.ts";

export const allGroups: readonly AuditGroupSpec[] = [
    htmlW3CGroup,
    accessibilityGroup,
    performanceGroup,
    securityBestPracticesGroup,
    seoStructuredDataGroup,
    agenticWebGroup,
    cssDesignQualityGroup
];

export const suiteMetadata = {
    name: "Web Quality Suite (Esperluette + Lighthouse + Safari)",
    fileName: "WebQualitySuite.audit",
    description:
        "Complete shareable Safari Web Inspector Audit framework combining Apple Safari Accessibility, Google Lighthouse 13 (Performance, Accessibility, Best Practices, SEO, Agentic Browsing), W3C/WHATWG HTML & CSS validation, strict CSP/OWASP Top 10/ASVS security, and Esperluette quality harnesses.",
    supports: 1,
    setup: setupFunction
} as const;
