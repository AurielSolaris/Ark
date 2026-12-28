package main;

use "rune:dom";

public Element App() {
    template {
        <div>
            <a class="skip-link" href="#main">Skip to main content</a>
            <header class="masthead" id="top">
                <div class="wrap masthead-inner">
                    <a class="wordmark" href="#top">
                        <img src="./assets/ark-mark.png" alt="" width="44" height="44" />
                        <span>Ark</span>
                    </a>
                    <nav aria-label="Main navigation">
                        <a href="#quickstart">Quickstart</a>
                        <a href="#tools">Tools</a>
                        <a class="source-link" href="https://github.com/AurielSolaris/Ark">GitHub <span aria-hidden="true">↗</span></a>
                    </nav>
                </div>
            </header>
            <main id="main">
                <section class="hero" aria-labelledby="intro-title">
                    <img class="hero-art" src="./assets/open-water.webp" alt="" width="1536" height="1024" fetchpriority="high" />
                    <div class="wrap hero-inner">
                        <div class="hero-copy">
                            <p class="kicker"><span aria-hidden="true"></span> In development</p>
                            <h1 id="intro-title">A Linux<br /><em>container engine.</em></h1>
                            <p class="hero-description">Build the open-source launcher, check a configuration, and talk to Ark’s local control server.</p>
                            <a class="button" href="#quickstart">Get started <span aria-hidden="true">↓</span></a>
                        </div>
                    </div>
                </section>
                <section class="wrap quickstart" id="quickstart" aria-labelledby="quickstart-title">
                    <div class="quickstart-copy">
                        <h2 id="quickstart-title">Build Ark locally.</h2>
                        <p>From the Ark checkout, use RuneScript, NASM, and a C toolchain to build the Linux x86-64 launcher.</p>
                        <div class="build-command" aria-label="Build command"><code>runescript build --target native --arch x86-64 --externlibc=gnu -o ark cli/launcher.rsc</code></div>
                        <a class="text-link" href="https://github.com/AurielSolaris/Ark#build-and-run">Read the build instructions <span aria-hidden="true">↗</span></a>
                    </div>
                    <div class="terminal">
                        <div class="terminal-heading">
                            <span class="terminal-icon" aria-hidden="true">›_</span>
                            <h3>Example CLI session</h3>
                        </div>
                        <fieldset class="examples">
                            <legend class="visually-hidden">Choose a command example</legend>
                            <input class="visually-hidden" type="radio" name="example" id="example-version" checked="checked" aria-controls="output-version" />
                            <input class="visually-hidden" type="radio" name="example" id="example-config" aria-controls="output-config" />
                            <input class="visually-hidden" type="radio" name="example" id="example-ping" aria-controls="output-ping" />
                            <div class="example-labels">
                                <label for="example-version">Version</label>
                                <label for="example-config">Check config</label>
                                <label for="example-ping">Ping server</label>
                            </div>
                            <div class="example" id="output-version">
                                <div class="transcript"><code><span class="command"><span aria-hidden="true">$ </span>./ark --version</span><span>ark 0.1.0-dev</span></code></div>
                            </div>
                            <div class="example" id="output-config">
                                <div class="transcript"><code><span class="command"><span aria-hidden="true">$ </span>./ark config check config/example.json</span><span>&#123;</span><span>  "dataRoot": "/var/lib/ark",</span><span>  "runtimeExecutable": "crun"</span><span>&#125;</span></code></div>
                            </div>
                            <div class="example" id="output-ping">
                                <div class="transcript"><code><span class="comment"># With ./ark serve running in another terminal</span><span class="command"><span aria-hidden="true">$ </span>./ark ping</span><span>pong</span></code></div>
                            </div>
                        </fieldset>
                    </div>
                </section>
                <section class="tools" id="tools" aria-labelledby="tools-title">
                    <div class="wrap">
                        <h2 id="tools-title">What you can use today</h2>
                        <ul class="tool-list">
                            <li>
                                <code>ark config check</code>
                                <h3>Configuration</h3>
                                <p>Validate a JSON file and print the effective data path and runtime settings.</p>
                                <a class="text-link" href="https://github.com/AurielSolaris/Ark#build-and-run">Configuration defaults <span aria-hidden="true">↗</span></a>
                            </li>
                            <li>
                                <code>ark serve · ark ping</code>
                                <h3>Local control</h3>
                                <p>Start the foreground server and check its response over a Unix socket.</p>
                                <a class="text-link" href="https://github.com/AurielSolaris/Ark/blob/main/docs/guides/local-control.md">Local control guide <span aria-hidden="true">↗</span></a>
                            </li>
                            <li>
                                <code>ark ui</code>
                                <h3>Desktop dashboard</h3>
                                <p>Check the same server from Ark’s desktop dashboard on X11 or XWayland.</p>
                                <a class="text-link" href="https://github.com/AurielSolaris/Ark/blob/main/docs/guides/desktop.md">Desktop guide <span aria-hidden="true">↗</span></a>
                            </li>
                        </ul>
                    </div>
                </section>
            </main>
            <footer class="footer">
                <div class="wrap footer-inner">
                    <a class="wordmark" href="#top">
                        <img src="./assets/ark-mark.png" alt="" width="36" height="36" />
                        <span>Ark</span>
                    </a>
                    <a href="https://github.com/AurielSolaris/Ark/blob/main/LICENSE">Apache 2.0 License</a>
                </div>
            </footer>
        </div>
    }
}

protected int main() {
    dom.renderApp(App, "#app");
    return 0;
}
