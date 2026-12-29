.pragma library

// Live wallpaper catalogs beside MotionBGs. Each one is read through what the site publishes:
// LiveWallpapers4Free through its WordPress API, MoeWalls through its search and tag pages (it closes its API).
// Only links on the catalog's own host are kept, so a post can't point a download anywhere else.

const names = { moewalls: "MoeWalls", lw4f: "LiveWallpapers4Free", safebooru: "Safebooru", danbooru: "Danbooru", desktophut: "DesktopHut", sakuga: "Sakugabooru", commonsvideo: "Commons Video" }
const hosts = { moewalls: "https://moewalls.com", lw4f: "https://livewallpapers4free.com" }

// Catalogs that say nothing of a loop but its title. There a title that names a person is not taken as safe; DesktopHut
// neither rates nor tags its anime art, so with suggestive art off it keeps to scenery, cars, space and the like.
const people = /(^|[^a-z])(girls?|women|woman|lady|babes?|waifus?|maid|beauty|hot)([^a-z]|$)/i
const unrated = /(^|[^a-z])(anime|cute|lace|live2d|genshin|honkai|star rail|zenless|wuthering|nikke|azur lane|blue archive|arknights|fate|hololive|vtuber|shinobi)([^a-z]|$)/i
function unsure(id, title) {
    return (id === "desktophut" || id === "motionbgs") && people.test(title) || id === "desktophut" && unrated.test(title)
}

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
            + "&_fields=id,link,title,content,class_list"
    }
    if (id === "moewalls") {
        // Its tag pages don't cover every name (series are categories there): a tag searches instead.
        const paged = pageNumber > 1 ? "page/" + pageNumber + "/" : ""
        return hosts.moewalls + "/" + paged + (query.length > 0 ? "?s=" + encodeURIComponent(query) : "")
    }
    const q = query, n = Math.max(1, Math.min(50, Math.floor(limit || 24))), p = pageNumber
    if (id === "desktophut")
        return "https://www.desktophut.com/search/" + encodeURIComponent(q.replace(/^tag:/,"").replace(/-/g," ") || "landscape") + "?page=" + p
    if (id === "commonsvideo")
        return "https://commons.wikimedia.org/w/api.php?action=query&format=json&generator=search&gsrsearch="
            + encodeURIComponent((q || "aurora") + " filetype:video") + "&gsrnamespace=6&gsrlimit=" + n
            + "&gsroffset=" + ((p-1)*n) + "&prop=imageinfo&iiprop=url%7Csize%7Cmime&iiurlwidth=600"
    if (id === "safebooru")
        return "https://safebooru.org/index.php?page=dapi&s=post&q=index&json=1&tags="
            + encodeURIComponent(q || "scenery landscape") + "&limit=" + n + "&pid=" + (p-1)
    // Public Danbooru queries allow two tags, one reserved for rating.
    if (id === "danbooru" || id === "sakuga") {
        const animation = id === "sakuga"
        const endpoint = animation ? "https://www.sakugabooru.com/post.json" : "https://danbooru.donmai.us/posts.json"
        const term = q.toLowerCase().replace(/\s+/g, "_") || (animation ? "background_animation" : "scenery")
        return endpoint + "?tags=" + encodeURIComponent(term + (animation ? " rating:s" : " rating:g"))
            + "&limit=" + n + "&page=" + p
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
            tags: Array.from(post.class_list ?? []).filter(name => String(name).startsWith("tag-")).map(name => name.slice(4).replace(/-/g, "_")).join(" "),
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
    return supports(id) ? _parseRecovered(id, body) : []
}

// The signed download link on a MoeWalls wallpaper page, or "" when the page has none.
function moeWallsDownload(html) {
    const token = /id="moe-download"[^>]*\bdata-url="([A-Za-z0-9%._~-]+)"/.exec(html || "")?.[1] ?? ""
    return token.length > 0 ? "https://go.moewalls.com/download.php?video=" + token : ""
}

function desktopMovie(html) {
    const href = /<a\b[^>]*\bhref="(https:\/\/media\.desktophut\.com\/files\/[^"<>?#]+\.mp4)"[^>]*\bid="primaryDownloadBtn"/i.exec(html)?.[1]
    return href || ""
}
function _parseRecovered(id, body) {
    const output = []
    function add(key, title, preview, file, page, extras) {
        if (!key || !preview || !file || !page) return
        const extension = (id === "desktophut") ? "mp4" : String(file).split("?")[0].split(".").pop().toLowerCase()
        if (!(["desktophut", "sakuga", "commonsvideo"].includes(id) ? ["webm","mp4"] : ["png","jpg","jpeg","webp","gif"]).includes(extension)) return
        const image = Object.assign({
            id: String(key), title: String(title || ""), tags: "", rating: "s", is_nsfw: false,
            preview_url: preview, sample_url: preview, file_url: file, file_ext: extension,
            source: page, page_url: page, md5: id + ":" + key, is_video: ["desktophut", "sakuga", "commonsvideo"].includes(id), width: 0, height: 0
        }, extras)
        if (image.height) image.aspect_ratio = image.width / image.height
        output.push(image)
    }
    if (id === "desktophut") {
        const cards = /<a\b([^>]*\bclass="wallpaper-card"[^>]*)>([\s\S]*?)<\/a>/gi
        let card
        while ((card = cards.exec(body)) !== null) {
            const slug = /\bhref="\/([\w-]+)"/.exec(card[1])?.[1]
            const title = /\btitle="([^"]+)"/.exec(card[1])?.[1]?.split(" — ")[0] || slug
            const preview = /https:\/\/www\.desktophut\.com\/images\/[\w-]+\.(?:webp|jpe?g|png)/i.exec(card[2])?.[0]
            const motion = /https:\/\/media\.desktophut\.com\/previews\/[\w-]+\.mp4/.exec(card[2])?.[0]
            if (!slug || !preview) continue
            const host = "https://www.desktophut.com/"
            const size = /badge-res[^>]*>\s*(\d{3,5})\s*x\s*(\d{3,5})/i.exec(card[2])
            const width = Number(size?.[1] ?? 1920), height = Number(size?.[2] ?? 1080)
            // The site covers its adult art with this one picture.
            add(slug, decode(title), preview, host + slug, host + slug, {slug: slug, motion_url: motion || "", is_nsfw: /\/nsfw_min\./.test(preview),
                width: width, height: height, quality: width >= 3840 ? "4K" : width >= 2560 ? "2K" : "HD"})
        }
        return output
    }
    const json = JSON.parse(body)
    if (id === "commonsvideo") {
        const pages = json?.query?.pages ?? {}
        Object.keys(pages).sort((a,b) => pages[a].index - pages[b].index).forEach(key => {
            const item = pages[key], info = item.imageinfo?.[0]
            if (!info || !["video/webm","video/mp4"].includes(info.mime) || info.size > 200*1024*1024) return
            if (![info.url,info.thumburl].every(url => /^https:\/\/(?:upload|thumb)\.wikimedia\.org\//.test(url))
                || !/^https:\/\/commons\.wikimedia\.org\//.test(info.descriptionurl)) return
            add(key, item.title.replace(/^File:/,""), info.thumburl, info.url, info.descriptionurl,
                {width: info.width, height: info.height, file_size: info.size})
        })
    } else if (id === "danbooru" || id === "sakuga") {
        const animation = id === "sakuga"
        const origin = animation ? "https://www.sakugabooru.com/data/" : "https://cdn.donmai.us/"
        const page = animation ? "https://www.sakugabooru.com/post/show/" : "https://danbooru.donmai.us/posts/"
        for (const post of Array.isArray(json) ? json : []) {
            if (post.rating !== (animation ? "s" : "g") || !/^\d+$/.test(post.id)
                || post.is_deleted || post.is_banned || post.is_pending || post.status === "deleted"
                || post.file_size > 200 * 1024 * 1024) continue
            const thumb = animation ? post.preview_url : post.preview_file_url
            const sample = animation ? thumb : post.large_file_url || thumb
            if (![post.file_url, thumb, sample].every(url => String(url).startsWith(origin))) continue
            const tags = post.tag_string || post.tags || ""
            add(post.id, (post.tag_string_copyright || "").replace(/_/g, " "), thumb, post.file_url, page + post.id,
                { width: post.image_width || post.width, height: post.image_height || post.height,
                  sample_url: sample, tags: tags, author: post.tag_string_artist || "", file_size: post.file_size })
        }
    } else if (id === "safebooru") {
        for (const post of Array.isArray(json) ? json : []) {
            if (!["general","s"].includes(post.rating) || !/^\d+$/.test(post.id)) continue
            if (![post.file_url,post.preview_url,post.sample_url || post.file_url].every(h => /^https:\/\/(?:[\w-]+\.)?safebooru\.org\//.test(h))) continue
            add(post.id, "", post.preview_url, post.file_url, "https://safebooru.org/index.php?page=post&s=view&id=" + post.id,
                {width: post.width, height: post.height, sample_url: post.sample_url || post.preview_url, tags: post.tags || ""})
        }
    }
    return output
}
