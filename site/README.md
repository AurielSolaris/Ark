# Ark website

The landing page is authored in [RuneScript](main.rsc) using `rune:dom`. The web target prerenders the page to HTML. The command examples use native radio controls and CSS.

From the repository root, build and preview the site with a RuneScript compiler that supports the web target.

```sh
runescript build --target web site
runescript preview site/dist
```

Open the URL printed by `preview`. The generated site lives in `site/dist`. RuneScript requires a fresh output directory, so move the previous build aside or select another path with `-o` when rebuilding.
