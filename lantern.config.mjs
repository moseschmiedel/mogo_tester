// Lantern🏮 settings for the mogo-tester documentation site.
export default {
  title: 'Mogo Tester',
  description: 'Compile and run Mojo test files, doctests, and compile-only checks with one command.',
  repository: 'https://github.com/moseschmiedel/mogo_tester',
  // GitHub Pages root. The workflow builds main into dev/, releases into
  // v<version>/, and PRs into pr-preview/pr-<number>/ via DOCS_BASE_URL.
  baseUrl: 'https://moseschmiedel.github.io/mogo_tester/',
  version: ({ read }) => read('recipe/recipe.yaml').match(/^\s+version: "([^"]+)"/m)[1],
  content: 'docs/src',
  examples: 'docs/examples',
  mojo: ['pixi', 'run', 'mojo'],
  api: null,
  checks: {
    // Every example test file must behave as its page describes.
    beforeBuild: ['make build', 'pixi run -e default ./bin/mogo-tester --recursive --doctests docs/examples/doctests docs/examples'],
    afterBuild: [],
  },
  sidebar: [{ label: 'Overview', link: '/' }, 'usage', 'test-kinds', 'reference'],
};
