# Ark website

The landing page uses RuneScript and `rune:dom`. The web builder prerenders the landing page and renders each Markdown file in [the repository docs](../docs/README.md) to its own page.

From the repository root, use Python 3 and a RuneScript compiler with web documentation tree support.

```sh
python3 site/build.py
runescript preview site/dist
```

The build stages the site source alongside the repository Markdown so the docs have one source of truth. The output goes to `site/dist` and needs a fresh directory. Use `python3 site/build.py -o /path/to/new-output` for another build location. The site uses relative asset and navigation links so it can be served under a project path.
