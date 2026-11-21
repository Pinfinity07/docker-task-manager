# Client

React + Vite frontend for Docker Task Manager. See the [root README](../README.md) for the full project.

## Scripts

| Command           | What it does                                                   |
|-------------------|----------------------------------------------------------------|
| `npm run dev`     | Vite dev server with hot reload; proxies `/api` to `localhost:5003` |
| `npm run build`   | Production build into `dist/`                                  |
| `npm run lint`    | ESLint                                                         |
| `npm run preview` | Serve the production build locally                             |

The API must be running for `npm run dev` (for example `docker compose up -d server` from the repo root).

## Production image

The `Dockerfile` builds the app with Vite, then serves `dist/` with Nginx ([nginx.conf](nginx.conf)), which also proxies `/api/` to the `server` container so the browser talks to a single origin.

## Structure

- `src/App.jsx`: the whole UI and its API calls
- `src/App.css`: component styles
- `src/index.css`: design tokens (light and dark) and base styles
