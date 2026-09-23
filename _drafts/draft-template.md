---
layout: post
title: "Markdown Quick Reference"
categories: tutorial
keywords: markdown; tutorial;
published: false
---

## Text Formatting

| Syntax | Result |
|--------|--------|
| `**bold**` | **bold** |
| `*italic*` | *italic* |
| `` `inline code` `` | `inline code` |
| `[link text](url)` | [example](https://example.com) |
| `![alt text](image.png)` | (image) |

## Lists

### Unordered (bulleted)

Use `-`, `*`, or `+` (all produce the same result):

```markdown
- Item one
- Item two
  - Nested item
  - Another nested
- Item three
```

- Item one
- Item two
  - Nested item
  - Another nested
- Item three

### Ordered (numbered)

```markdown
1. First item
2. Second item
   1. Sub-item A
   2. Sub-item B
3. Third item
```

1. First item
2. Second item
   1. Sub-item A
   2. Sub-item B
3. Third item

> **Tip:** The actual numbers don't matter — Markdown auto-numbers. `1. 1. 1.` renders as `1. 2. 3.`

## Math

Inline math: $E = mc^2$

Block math:

<div class="math">
\begin{alignat*}{4}
	f(x) & {}={} x^2 + 2x + 1 \\
\end{alignat*}
</div>

## Code Blocks

````markdown
```cpp
#include <iostream>
int main() {
    std::cout << "Hello!" << std::endl;
    return 0;
}
```
````

```cpp
#include <iostream>
int main() {
    std::cout << "Hello!" << std::endl;
    return 0;
}
```

## Links to Other Posts

```markdown
[Post Title]({{ site.baseurl }}{% link _posts/2023-10-22-general_shortest_path_algorithm.md %})
```

## Blockquotes

```markdown
> This is a quote.
> It can span multiple lines.
```

> This is a quote.
> It can span multiple lines.

## Headings

```markdown
# Heading 1
## Heading 2
### Heading 3
```

## Horizontal Rule

```markdown
---
```

## Side Notes

Use for supplementary content, interesting tangents, or optional details.

### Without title

```html
<div class="aside" markdown="1">
This is an aside with additional context or interesting details.
</div>
```

### With title

```html
<div class="aside" markdown="1">
**Historical Note**

Here's some interesting background information that enriches the main content.
</div>
```

<div class="aside" markdown="1">
**Implementation Insight**

This section contains deeper technical details. While not essential for understanding the main algorithm, it provides valuable context for those interested in the implementation.

```cpp
// Some interesting implementation detail
template<typename T>
void interesting_helper(T&& value) {
    // ...
}
```
</div>

---

That's the essentials. Copy this template for new posts and delete what you don't need.
