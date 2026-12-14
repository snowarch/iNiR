.pragma library

// Live wallpaper catalogs beside MotionBGs. Each one is read through what the site publishes:
// LiveWallpapers4Free through its WordPress API, MoeWalls through its search and tag pages (it closes its API).
// Only links on the catalog's own host are kept, so a post can't point a download anywhere else.

const names = { moewalls: "MoeWalls", lw4f: "LiveWallpapers4Free" }
const hosts = { moewalls: "https://moewalls.com", lw4f: "https://livewallpapers4free.com" }

function supports(id) { return Object.prototype.hasOwnProperty.call(names, id) }

function _words(tags) {
    return (tags || []).map(tag => String(tag).trim()).filter(tag => tag.length > 0 && !tag.startsWith("-"))
}

// A search URL. A `tag:name` and plain words both search; nothing browses the newest loops.
function uri(id, tags, page, limit) {
    const words = _words(tags)
    const pageNumber = Math.max(1, Math.floor(page || 1))
    const tag = words.length === 1 && words[0].startsWith("tag:") ? words[0].slice(4) : ""
    const query = (tag || words.join(" ")).replace(/[-_]+/g, " ").trim()
    if (id === "lw4f") {
        const count = Math.max(1, Math.min(50, Math.floor(limit || 24)))
        return hosts.lw4f + "/wp-json/wp/v2/posts?per_page=" + count + "&page=" + pageNumber
            + (query.length > 0 ? "&search=" + encodeURIComponent(query) : "")
            + "&_fields=id,link,title,content"
    }
    if (id === "moewalls") {
        // Its tag pages don't cover every name (series are categories there): a tag searches instead.
        const paged = pageNumber > 1 ? "page/" + pageNumber + "/" : ""
        return hosts.moewalls + "/" + paged + (query.length > 0 ? "?s=" + encodeURIComponent(query) : "")
    }
    return ""
}

function decode(text) {
    return String(text || "")
        .replace(/&#(\d+);/g, (all, code) => String.fromCharCode(Number(code)))
        .replace(/&amp;/g, "&").replace(/&quot;/g, "\"").replace(/&#039;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">")
        .trim()
}

function _entry(id, key, extras) {
    return Object.assign({
        id: String(key), slug: String(key), title: "", tags: "", rating: "s", is_nsfw: false,
        width: 1920, height: 1080, aspect_ratio: 16 / 9, file_ext: "mp4", is_video: true,
        md5: id + ":" + key, quality: "HD", file_url_4k: "", motion_url: ""
    }, extras)
}

function _parseMoeWalls(html) {
    const out = []
    const seen = {}
    const card = /<article class="([^"]*\bentry-tpl-grid\b[^"]*)">([\s\S]*?)<\/article>/g
    let match = null
    while ((match = card.exec(html || "")) !== null) {
        const classes = match[1]
        const body = match[2]
        const link = /<a title="([^"]*)" class="g1-frame" href="(https:\/\/moewalls\.com\/[a-z0-9-]+\/([a-z0-9-]+)\/)"/.exec(body)
        const thumb = /src="(https:\/\/moewalls\.com\/wp-content\/uploads\/(\d{4})\/\d{2}\/([\w-]+?)-thumb-364x205\.jpg)"/.exec(body)
        if (!link || !thumb || seen[link[3]])
            continue
        seen[link[3]] = true
        const size = /\bresolutions-(\d{3,5})x(\d{3,5})\b/.exec(classes)
        const width = size ? Number(size[1]) : 1920
        const height = size ? Number(size[2]) : 1080
        const tags = (classes.match(/\btag-[a-z0-9-]+/g) || []).map(tag => tag.slice(4).replace(/-z$/, "").replace(/-/g, "_"))
        const category = /\bcategory-([a-z0-9-]+)/.exec(classes)?.[1] ?? ""
        const title = decode(link[1]).replace(/\s+Live Wallpaper$/i, "")
        out.push(_entry("moewalls", link[3], {
            title: title, tags: tags.join(" "), category: category.replace(/-/g, " "),
            width: width, height: height, aspect_ratio: height > 0 ? width / height : 16 / 9,
            quality: width >= 3840 ? "4K" : width >= 2560 ? "2K" : "HD",
            // The 364x205 thumbnail is the one the page links; the 728x410 one is missing for some posts.
            preview_url: thumb[1],
            sample_url: thumb[1].replace("-thumb-364x205.jpg", "-thumb.jpg"),
            motion_url: hosts.moewalls + "/wp-content/uploads/preview/" + thumb[2] + "/" + thumb[3] + "-preview.webm",
            // The download link is signed per visit: the wallpaper's page is read when it's chosen.
            file_url: link[2], page_url: link[2], source: link[2]
        }))
    }
    return out
}

function _parseLw4f(body) {
    const out = []
    const posts = JSON.parse(body)
    for (const post of Array.isArray(posts) ? posts : []) {
        const page = String(post?.link ?? "")
        if (!/^https:\/\/livewallpapers4free\.com\/[\w-]+\/$/.test(page) || !/^\d+$/.test(String(post?.id ?? "")))
            continue
        const html = String(post.content?.rendered ?? "")
        const poster = /poster="(https:\/\/livewallpapers4free\.com\/wp-content\/uploads\/[\w.\/-]+\.(?:jpg|jpeg|png|webp))"/i.exec(html)?.[1]
        const motion = /<source src="(https:\/\/livewallpapers4free\.com\/wp-content\/uploads\/[\w.\/-]+\.mp4)"/i.exec(html)?.[1]
        const downloads = {}
        const links = /Download [^<]*?(1920|2560|3840)(?:&#215;|×|x)(1080|1440|2160)[\s\S]{0,450}?href="(https:\/\/livewallpapers4free\.com\/download\/\d+\/)"/gi
        let link = null
        while ((link = links.exec(html)) !== null)
            if (!downloads[link[1]]) downloads[link[1]] = link[3]
        const hd = downloads[1920] || downloads[2560]
        const best = downloads[3840] || ""
        if (!poster || !(hd || best))
            continue
        const slug = page.replace(/\/$/, "").split("/").pop()
        const width = best ? 3840 : downloads[2560] ? 2560 : 1920
        out.push(_entry("lw4f", String(post.id), {
            slug: slug, title: decode(post.title?.rendered).replace(/\s*[–—-]\s*/g, " – "),
            width: width, height: Math.round(width * 9 / 16),
            quality: best ? "4K" : "HD",
            preview_url: poster, sample_url: poster, motion_url: motion || "",
            file_url: hd || best, file_url_4k: hd && best ? best : "",
            page_url: page, source: page
        }))
    }
    return out
}

function parse(id, body) {
    if (id === "moewalls") return _parseMoeWalls(body)
    if (id === "lw4f") return _parseLw4f(body)
    return []
}

// The signed download link on a MoeWalls wallpaper page, or "" when the page has none.
function moeWallsDownload(html) {
    const token = /id="moe-download"[^>]*\bdata-url="([A-Za-z0-9%._~-]+)"/.exec(html || "")?.[1] ?? ""
    return token.length > 0 ? "https://go.moewalls.com/download.php?video=" + token : ""
}
