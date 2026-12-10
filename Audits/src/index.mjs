import { setupFunction } from "./setup.js";
import { htmlW3CGroup } from "./groups/html-w3c.mjs";
import { accessibilityGroup } from "./groups/accessibility.mjs";
import { performanceGroup } from "./groups/performance.mjs";
import { securityBestPracticesGroup } from "./groups/security-best-practices.mjs";
import { seoStructuredDataGroup } from "./groups/seo-structured-data.mjs";
import { agenticWebGroup } from "./groups/agentic-web.mjs";
import { cssDesignQualityGroup } from "./groups/css-design-quality.mjs";

export const allGroups = [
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
        "Complete shareable Safari Web Inspector Audit framework combining Apple Safari Accessibility, Google Lighthouse 13 (Performance, Accessibility, Best Practices, SEO, Agentic Browsing), W3C/WHATWG HTML & CSS validation, strict CSP/OWASP security, and Esperluette quality harnesses.",
    supports: 1,
    setup: setupFunction
};
