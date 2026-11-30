# Jekyll Blog - Quick Instructions

## 1. Review Changes Locally

First time setup:
```bash
bundle install
```

Then:
```bash
bundle exec jekyll serve          # without drafts
bundle exec jekyll serve --drafts # with drafts
```

Open http://localhost:4000 in your browser. The site auto-reloads on file changes.

## 2. Upload Changes

```bash
git add .
git commit -m "your commit message"
git push origin main
```

GitHub Pages will automatically build and deploy the site (takes ~1-2 min).

## 3. Important Notes

- **New post?** Create a file in `_posts/` named `YYYY-MM-DD-title.md` with this header:
  ```yaml
  ---
  layout: post
  title: "Your Title"
  date: 2026-09-10
  categories: cpp
  ---
  ```
- **Drafts:** Put unfinished posts in `_drafts/` folder. Preview with `bundle exec jekyll serve --drafts`. To publish: set `published: true`, add date to filename (`YYYY-MM-DD-title.md`), move to `_posts/`.
- **Don't commit `_site/`** — it's already in `.gitignore`.
- **Config changes** to `_config.yml` require restarting `jekyll serve`.
- **Images:** Place in `assets/` and reference as `![alt](/assets/image.png)`.
- **Side notes:** Use `<div class="aside" markdown="1">...</div>` for supplementary content in a grey box with rounded corners. Add a title with `**Title**` inside the div.
- **Personal opinions:** Use `<div class="opinion" markdown="1">your opinion here</div>` for your personal views. Light blue box with "My take:" prefix.
- **Per-post custom CSS:** Add a `style` field in front matter:
  ```yaml
  style: |
    .post-content p { text-align: justify; }
  ```
- **Bold keywords in code blocks:** Add a kramdown IAL line *directly after* the closing fence (no blank line in between). The listed words are wrapped in `<strong>` inside that block only; other code blocks are untouched:
  ````
  ```python
  upon receive PREPARE(ts, m) from v:
  ```
  {: data-words="upon, deliver"}
  ````
- **TODOs while writing:**
  - Use `<!-- TODO: description -->` (invisible in output)
  - Or `<div class="todo-marker">description</div>` (visual yellow box)
  - List all TODOs: `./scripts/list-todos.sh`
