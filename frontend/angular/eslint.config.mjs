// @ts-check
import eslint from "@eslint/js";
import tseslint from "typescript-eslint";
import angular from "angular-eslint";
import unicorn from "eslint-plugin-unicorn";

export default tseslint.config(
  {
    files: ["**/*.ts"],
    extends: [
      eslint.configs.recommended,
      ...tseslint.configs.strictTypeChecked,
      ...angular.configs.tsRecommended,
      unicorn.configs.recommended,
    ],
    languageOptions: {
      parserOptions: {
        projectService: true,
        tsconfigRootDir: import.meta.dirname,
      },
    },
    processor: angular.processInlineTemplates,
    rules: {
      "@typescript-eslint/explicit-function-return-type": "error",
      "@typescript-eslint/no-explicit-any": "error",
      "@typescript-eslint/no-unused-vars": "error",
      "@typescript-eslint/consistent-type-imports": "error",
      "@typescript-eslint/no-floating-promises": "error",
      "@typescript-eslint/no-unsafe-assignment": "error",
      "@typescript-eslint/no-unsafe-member-access": "error",
      "@typescript-eslint/no-unsafe-return": "error",
      "@typescript-eslint/prefer-readonly": "error",
      "unicorn/filename-case": ["error", { "case": "kebabCase" }],
      "unicorn/name-replacements": "error",
      "unicorn/no-null": "off",
      "unicorn/prefer-module": "off",
      "unicorn/prefer-string-replace-all": "off",
      "unicorn/prefer-math-trunc": "off",
      // Added to the recommended preset after eslint-plugin-unicorn v63. Off so the v81
      // upgrade keeps the existing standard; enable individually when adopting them.
      "unicorn/consistent-boolean-name": "off",
      "unicorn/consistent-class-member-order": "off",
      "unicorn/no-asterisk-prefix-in-documentation-comments": "off",
      "unicorn/no-declarations-before-early-exit": "off",
      "unicorn/no-global-object-property-assignment": "off",
      "unicorn/no-non-function-verb-prefix": "off",
      "unicorn/no-top-level-assignment-in-function": "off",
      "unicorn/no-unnecessary-global-this": "off",
      "unicorn/no-unnecessary-parameters": "off",
      "unicorn/no-unsafe-json-serialization": "off",
      "unicorn/prefer-boolean-return": "off",
      "unicorn/prefer-combined-guards": "off",
      "unicorn/prefer-early-return": "off",
      "unicorn/prefer-global-number-constants": "off",
      "unicorn/prefer-https": "off",
      "unicorn/prefer-includes-over-repeated-comparisons": "off",
      "unicorn/prefer-number-coercion": "off",
      "unicorn/prefer-number-is-safe-integer": "off",
      "unicorn/prefer-object-define-properties": "off",
      "unicorn/prefer-scoped-selector": "off",
      "unicorn/prefer-simple-condition-first": "off",
      "unicorn/prefer-single-replace": "off",
      "unicorn/prefer-string-coercion": "off",
      "unicorn/prefer-string-repeat": "off",
      "unicorn/prefer-unicode-code-point-escapes": "off",
    },
  },
  {
    files: ["tests/e2e/**/*.ts"],
    extends: [
      eslint.configs.recommended,
      ...tseslint.configs.strictTypeChecked,
    ],
    languageOptions: {
      parserOptions: {
        projectService: false,
        project: "./tsconfig.e2e.json",
        tsconfigRootDir: import.meta.dirname,
      },
    },
    rules: {
      "@typescript-eslint/explicit-function-return-type": "off",
      "@typescript-eslint/no-unused-vars": "error",
      "@typescript-eslint/no-floating-promises": "error",
      "@typescript-eslint/no-unsafe-assignment": "off",
      "@typescript-eslint/no-unsafe-call": "error",
      "@typescript-eslint/no-unsafe-member-access": "off",
      "unicorn/name-replacements": "error",
      "unicorn/filename-case": ["error", { "case": "kebabCase" }],
      "unicorn/no-null": "error",
    },
  },
  {
    files: ["**/*.html"],
    extends: [
      ...angular.configs.templateRecommended,
      ...angular.configs.templateAccessibility,
    ],
    rules: {},
  },
  {
    // Test hosts set plain fields and call detectChanges(), so they need eager checking.
    files: ["src/**/*.spec.ts"],
    rules: {
      "@angular-eslint/prefer-on-push-component-change-detection": "off",
    },
  },
  {
    files: ["src/app/environments/**/*.ts"],
    rules: {
      "unicorn/name-replacements": "off",
    },
  }
);
