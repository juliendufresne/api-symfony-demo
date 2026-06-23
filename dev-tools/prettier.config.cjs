// prettier.config.cjs
// Prettier-specific options only.
// Indentation, line width, line endings, and charset come from .editorconfig —
// Prettier reads it directly. Only options that .editorconfig cannot express are listed here.
// .cjs extension prevents Node from treating this as ESM when the generated project
// has "type": "module" in package.json.
module.exports = {
  singleQuote: true,
  jsxSingleQuote: false,
  trailingComma: 'all',
  semi: false,
  overrides: [
    {
      files: '**/*.md',
      options: {
        proseWrap: 'always',
      },
    },
  ],
}
