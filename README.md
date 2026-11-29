# VideoFinder — YouTube Search PWA

A responsive, installable Progressive Web App that searches the **real YouTube catalog** using the official YouTube Data API v3 and plays selected videos using YouTube's embedded player.

## Important: API key required

YouTube's official search API requires a Google Cloud API key. This project does not include one.

1. Open https://console.cloud.google.com/
2. Create or select a Google Cloud project.
3. Enable **YouTube Data API v3**.
4. Create an API key under APIs & Services → Credentials.
5. For a public deployment, restrict the key to your website's HTTP referrers and restrict its API access to YouTube Data API v3.
6. Open VideoFinder → Settings and paste the key.

The key is saved in this browser's local storage. Anyone who can inspect the browser on that device can access it. For a public app with multiple users, use a small server-side proxy to keep the API key private.

## Run locally

Service workers require localhost or HTTPS. From this folder run:

```bash
python -m http.server 8000
```

Then visit http://localhost:8000

## Deploy

Upload the contents of this folder to any static HTTPS host (for example GitHub Pages, Netlify, or Cloudflare Pages). Open the HTTPS URL on iPhone Safari, tap Share → Add to Home Screen.

## Features

- Real YouTube video search (relevance, newest, most viewed, top rated)
- Duration filter
- In-app YouTube playback and link to open on YouTube
- Saved videos stored locally
- Responsive dark interface
- Installable PWA shell with offline caching of the app interface

Search itself requires an internet connection and a valid API key. Video playback requires internet access. YouTube API quotas and YouTube's terms/policies apply.
