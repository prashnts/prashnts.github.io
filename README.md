[![noop.pw](riptide/assets/img/misc/banner-gh.png)](https://noop.pw)

This repo contains source code for my homepage at [noop.pw](https://noop.pw).

You may be looking for source of my [resume](https://noop.pw/resume).

## Quickstart

Node 22 or newer. `.npmrc` turns off install scripts.

- `npm ci` installs the packages.
- `npm start` builds into `public/`, serves it on [localhost:4282](http://localhost:4282), rebuilds and reloads the page on every change.
- `npm run build` builds `public/` once. Netlify runs this on `develop` (`netlify.toml`).
- `npm test` runs the `demi` tests (mocha + chai), `npm run lint` runs coffeelint.
- `docker compose up` does the same as `npm start` inside a container.

## More info
The build is [`build.coffee`](build.coffee): [Pug](riptide/markup) templates, [Stylus](riptide/styles) (with jeet and axis) and the CoffeeScript in `riptide/`.
The resume content is structured in a [`yaml` file](riptide/vita.yaml), which is transformed using [`demi`](demi/demi.coffee).
During transformation, the markdown in `yaml` is rendered to `html`, date-times are parsed and formatted to
more human readable format, and then passed to the template which renders a static html.


Thanks to [**Netlify**](https://www.netlify.com/open-source/) for powering this website. They're awesome!

## License
MIT
