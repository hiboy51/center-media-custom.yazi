# center-media-custom.yazi

这是 [ENEmyr/center-media.yazi](https://github.com/ENEmyr/center-media.yazi) 的独立 Fork。它支持按媒体类型编排元数据，根据预览区大小自动切换图文位置和列数，修复奇数行预览区的图像高度问题，并在本地视频缺少后续关键帧时用 FFmpeg 解码普通帧。

## 安装与更新

安装时运行 `ya pkg add hiboy51/center-media-custom`。从原版迁移时，将以下三处使用的插件名从 `center-media` 改为 `center-media-custom`，然后重新打开 Yazi。

- `yazi.toml` 中的预览器和预加载器
- `keymap.toml` 中切换图片和元数据的命令
- `init.lua` 中的 `require("center-media-custom"):setup(...)`

[完整排版示例](examples/compact.lua) 同时涵盖图片、视频、音乐。日常修改只需编辑自己的 `init.lua`。使用 `ya pkg upgrade` 时，Yazi 会更新受它管理且未锁定的包。请将自定义设置保存在插件目录外。

## 自适应图文布局

已配置 `layouts` 的媒体类型默认启用自适应布局。插件读取实际预览区、字符格像素大小和缓存画面的比例，按终端显示宽度测量每项元数据。它会比较以下几种排法，优先在完整显示字段的前提下保留更大的画面。

- 竖幅画面在宽窗中可占满高度，元数据放在右侧，与画面垂直居中对齐。
- 横幅画面或较窄的窗口通常把元数据排在下方。两列按从左到右、从上到下的顺序阅读，较长的字段可以独占一行。
- 窗口继续变窄时恢复单列。整行超宽或空间不足时沿用 Yazi 的换行、截断和滚动设置。没有自定义字段的类型仍使用原来的布局。

调整窗口大小时会重新排版。所有字段都放得下时，前后跳转视频或切换封面会保留整组字段。隐藏图片或元数据的快捷键仍然有效。

可以在 `setup` 里与 `layouts` 同级添加 `responsive = { position = "auto", columns = "auto" }`。两个选项相互独立。

| 选项 | 可选值 |
| --- | --- |
| `position` | `"auto"` 自动选择，`"right"` 优先放右侧，`"bottom"` 优先放下方 |
| `columns` | `"auto"` 自动选择，`1` 只用单列，`2` 尽量用两列 |

例如 `responsive = { position = "bottom", columns = 2 }` 优先在画面下放两列。放不下时自动回退。设为 `responsive = false` 可恢复原来的下方单列和滚动行为。未获得终端字符格尺寸时只在下方安排文字。

## 元数据排版

每个类型的行列表就是该类型的白名单。可配置的类型为 `video`、`image`、`audio`、`application` 和 `text`。原来的 `sections`、`skip_labels` 和 `skip_section_labels` 继续用于没有定义布局的类型。以下示例将容器、编码和大小放在一行，再依次显示分辨率、时长和位深。

```lua
require("center-media-custom"):setup({
  layouts = {
    video = {
      { label = "格式", fields = { "General.Format", "Video.Format", "General.File size" } },
      { label = "尺寸", fields = { "Video.Width", "Video.Height" }, sep = " × ", pixels = true },
      { label = "时长", fields = { { "General.Duration", "Video.Duration" } } },
      "Video.Bit depth",
    },
  },
})
```

| 设置 | 行为 |
| --- | --- |
| `video`、`audio`、`image` | 按 MIME 主类型选择布局。空列表隐藏普通字段，工具报错仍可显示。 |
| `"Video.Bit depth"` | 一行只显示一个字段，沿用原标签。区分大小写，名称以 `mediainfo 文件名` 的输出为准。 |
| `fields` | 按顺序组合多个字段，缺失值自动跳过，整行无值时不占空间。普通行中相邻相同的值只显示一次。 |
| 嵌套列表 | 按顺序取第一个有值的字段，适用于时长、码率或标题的不同来源。 |
| `label`、`sep` | 可改行名和分隔符。默认用首字段名和 ` · `，设 `label = ""` 可隐藏行名。 |
| `pixels = true` | 把两个像素值压缩成如 `1920 × 1080 px`，保留相等的宽和高。 |
| `Audio.Format`、`Audio #2.Format` | 前者选择第一条音轨，后者指定编号。 |

默认仍使用 Yazi 的视频预览和缓存。仅当本地视频没有产生目标缩略图时，插件才尝试解码普通帧。长关键帧间隔会增加首次定位的耗时。时间点沿用 Yazi 的整秒规则，因此相邻的滚动位置可能共用同一画面。

## 跟踪上游

本 Fork 已停用 [Review upstream changes](https://github.com/hiboy51/center-media-custom.yazi/actions/workflows/sync-upstream.yml) 的定时同步，保留兼容性测试。需要独立使用该工作流时，可重新启用并在 Actions 中手动运行。发现新提交后，独立的只读任务对试合并结果做语法检查和单元测试。遇到冲突时，先解决冲突再验证。

启用仓库变量 `UPSTREAM_PR=true` 和 GitHub 的 Actions 创建 PR 权限后，工作流将上游已有提交同步到本 Fork 的 `sync/upstream-main`，并新建或更新一条草稿 PR。它不会强推、批准或合并。关闭草稿会跳过该版本。可由维护者或 AI 评估每项改动，重点复查布局、图片尺寸、抽帧、依赖和工作流权限。建议保留上游提交历史，方便下次比较。只有进入本 Fork 默认分支的改动才会通过正常升级分发。

如果上游改动涉及工作流，请先审查权限。GitHub 可能阻止自动更新带有工作流改动的分支，此时可从检查报告的比较链接手动处理。

GitHub 可能在公开仓库连续 60 天没有活动时[暂停定时工作流](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/disable-and-enable-workflows)。也可以用[本地检查脚本](scripts/README.md)随时核对。

## Original preview features

Centered media previews for [Yazi](https://github.com/sxyazi/yazi): the image
horizontally, the image and its metadata as one block vertically, and the
metadata block horizontally.

The plugin comes with its own media previewer. It shows the file's `mediainfo`
output under a picture of it: the image itself, a frame of a video, the cover
art of an audio file or the artwork of an Adobe file. Subtitles get the
metadata alone. That previewer started out as
[mediainfo.yazi](https://github.com/boydaihungst/mediainfo.yazi), which is no
longer maintained, and is now maintained here as part of this plugin. Any other
previewer that draws through `ya.image_show()` can be centered instead.

<table>
  <tr>
    <th width="33%">Default</th>
    <th width="33%">Metadata hidden</th>
    <th width="33%">Image hidden</th>
  </tr>
  <tr>
    <td><img src="assets/preview.png" width="100%"
             alt="Yazi with an image preview: the image sits in the middle of the preview pane, its metadata centered underneath" /></td>
    <td><img src="assets/preview-metadata-hidden.png" width="100%"
             alt="The same preview with the metadata hidden: the image alone, centered in the pane" /></td>
    <td><img src="assets/preview-image-hidden.png" width="100%"
             alt="The same preview with the image hidden: the metadata alone, centered in the pane" /></td>
  </tr>
</table>

The image and the metadata can each be switched off while Yazi runs, see
[Keymaps](#keymaps).

## Why this exists

Yazi has no alignment setting for previews. `ya.image_show(url, rect)` always
anchors the image to the top-left corner of the rect it is given, and only
returns the size it ended up drawing at, which is too late to position anything
with. The open feature request is
[sxyazi/yazi#1141](https://github.com/sxyazi/yazi/issues/1141).

So this plugin works the rendered size out before drawing:

1. `ya.image_info()` gives the cached image's size in pixels.
2. The size of one terminal cell in pixels is learned at runtime, from the first
   draw the rect did not clip. There the image kept its cached pixel size, so
   pixels divided by cells is the size of one cell. It is kept in Yazi's sync
   state and reused for every image after that.
3. The predicted size gives the offsets, the image is drawn there, and the rect
   `ya.image_show()` returns is compared against the prediction. If it was off by
   more than one cell, the image is redrawn once at the corrected offset.

The first image of a session is drawn before any cell size is known, so it is
drawn once at the top-left and immediately redrawn centered. Every image after
that is positioned correctly on the first draw.

To keep the metadata under the image, the plugin reports the image to the
previewer as if it had started at the top of the rect, so the previewer lays its
metadata out directly below the shifted image. The gap that leaves at the bottom
equals the gap added at the top, which is what centers the two together.

## Requirements

- Yazi 26.9.1 or newer
- [mediainfo](https://mediaarea.net/en/MediaInfo) for the metadata
- [FFmpeg](https://ffmpeg.org), including `ffprobe`, for video thumbnails and
  audio cover art
- [ImageMagick](https://imagemagick.org) for HEIC, AVIF, JPEG XL, TIFF and Canon
  raw images, for Illustrator, Photoshop and EPS files (with
  [Ghostscript](https://ghostscript.com) for Illustrator and EPS), and for audio
  without cover art, which it marks in the cache with a blank image so the
  cover art is not looked for again
- [resvg](https://github.com/linebender/resvg) for SVG images

Without `mediainfo`, files go to the previewer Yazi itself would have used, so
images, video and PDFs are still previewed and centered, just without metadata.
Yazi has no previewer for audio, so audio keeps this one: the cover art, with a
two-line note under it saying that `mediainfo` could not be started. Whether
`mediainfo` is installed is checked once per session, so restart Yazi after
installing it.

Any image protocol Yazi supports works, including its fallbacks, because the
geometry is read back from Yazi rather than assumed.

## Installation

```sh
ya pkg add hiboy51/center-media-custom
```

### Coming from mediainfo.yazi

This includes earlier versions of center-media, which wrapped mediainfo.yazi:
once center-media has its own previewer, the mediainfo.yazi setup and keymaps
no longer reach it. The previewer is the one from mediainfo.yazi, so moving
over is a matter of renaming:

1. Remove the old plugin with `ya pkg delete boydaihungst/mediainfo`.
2. In `yazi.toml`, change `run = "mediainfo"` to `run = "center-media-custom"` in both
   the previewers and the preloaders. Arguments such as `--no-metadata` stay as
   they are.
3. In `init.lua`, move the options of `require("mediainfo"):setup()` into
   `require("center-media-custom"):setup()`.
4. In `keymap.toml`, change `plugin mediainfo --` to `plugin center-media-custom --`.

The cached metadata is stored the same way as before, so the existing cache
keeps working. One default differs: audio shows only the `General` and `Audio`
sections, described under [Options](#options).

## Usage

Point the previewers and preloaders for media files at this plugin. Give both
the same rules and arguments, so that the preloader prepares what the previewer
is going to show:

```toml
[[plugin.prepend_previewers]]
mime = "{audio,video,image}/*"
run  = "center-media-custom"

[[plugin.prepend_preloaders]]
mime = "{audio,video,image}/*"
run  = "center-media-custom"
```

Subtitles and Adobe files are previewed too once they are routed here. Some
Illustrator files are detected as `application/pdf`, which is why the extension
rule is there as well:

```toml
[[plugin.prepend_previewers]]
mime = "application/{subrip,postscript,illustrator,dvb.ait,vnd.adobe.illustrator,eps}"
run  = "center-media-custom"

[[plugin.prepend_previewers]]
url = "*.{ai,eps,ait}"
run = "center-media-custom"

[[plugin.prepend_preloaders]]
mime = "application/{subrip,postscript,illustrator,dvb.ait,vnd.adobe.illustrator,eps}"
run  = "center-media-custom"

[[plugin.prepend_preloaders]]
url = "*.{ai,eps,ait}"
run = "center-media-custom"
```

Any other format [mediainfo supports](https://mediaarea.net/en/MediaInfo/Support/Formats)
can be added the same way. Yazi's spotter (`<Tab>` by default) shows a file's
MIME type.

Two arguments trim the preview: `--no-metadata` shows only the image, and
`--no-preview` shows only the metadata. Give them to the previewer and the
preloader alike:

```toml
[[plugin.prepend_previewers]]
mime = "video/*"
run  = "center-media-custom --no-preview"

[[plugin.prepend_preloaders]]
mime = "video/*"
run  = "center-media-custom --no-preview"
```

### Options

`setup` is optional. These are the defaults:

```lua
require("center-media-custom"):setup({
  -- Centering
  target     = "mediainfo", -- previewer to center; "mediainfo" is the bundled one
  horizontal = true,        -- center the image left to right
  vertical   = true,        -- center image and metadata together, top to bottom
                            -- (the metadata alone when there is no image)
  text       = "block",     -- "block", "center" or "off"

  -- Metadata shown by the bundled previewer
  -- Applies only to types with a custom layouts list. Set false for classic scrolling.
  responsive = { position = "auto", columns = "auto" },  -- "right" or "bottom", 1 or 2
  sections = {
    audio = { "General", "Audio" },
  },
  skip_labels = {
    "Complete name",
    "CompleteName_Last",
    "Unique ID",
    "File size",
    "Format/Info",
    "Codec ID/Info",
    "MD5 of the unencoded content",
  },
  skip_section_labels = {},
})
```

`text` picks how the metadata is centered:

- `block` keeps every line left-aligned and centers the block as a whole. So
  that one long line, such as the encoder settings of many videos, does not
  stretch the block across the pane, the bundled previewer cuts a line wider
  than the pane to the width of the widest line that fits and ends it in an
  ellipsis, or wraps it at that width when Yazi's `preview.wrap` is on. A block
  from another previewer that is as wide as the pane stays where it is.
- `center` centers each line on its own. With another previewer, a line wider
  than the pane then loses its beginning as well as its end.
- `off` leaves the metadata where the previewer puts it, left to right. Top to
  bottom, `vertical` still centers metadata shown without an image.

`sections` picks which sections of the `mediainfo` output to show, by the
file's MIME top-level type (`audio`, `video`, `image` and so on). A type that is
not listed shows every section. The default shows only `General` and `Audio`
for audio files, because the `Image` section there describes the cover art,
which is already on screen as the preview image. For the same reason, audio
with its sections picked also drops the `Cover` lines under `General`. Section
names are written as `mediainfo` prints them, and numbered ones such as
`Audio #2` match their base name. Setting `sections` replaces the default table
as a whole, and `sections = false` shows every section of every file.
Audiobooks keep their chapter list with `audio = { "General", "Audio", "Menu" }`.

The type is the one Yazi detects, which is not always the obvious one. Yazi
may, for example, report Matroska audio (`.mka`) or WMA files as `video/*`,
and those then show every section.

`skip_labels` hides the lines with these labels, the part before the colon.
Setting it replaces the default list, and `skip_labels = false` hides nothing.

`skip_section_labels` hides only the heading line of the sections named, for
example `{ "General" }`, and keeps their content. Use `sections` to drop a whole
section.

A previewer argument overrides `target`, so another previewer can be centered
without a second copy of the plugin:

```toml
[[plugin.prepend_previewers]]
mime = "font/*"
run  = "center-media-custom font"
```

Whether that looks right depends on the previewer. One that deliberately parks
its image in a corner will have it centered in that corner instead. Scrolling
always goes to `target`, because Yazi does not pass a previewer's arguments on
to its seek. The `sections` and `skip_*` options only apply to the bundled
previewer.

### Keymaps

These actions switch the metadata and the image on and off while Yazi runs.
They apply to every file until `reset`, which goes back to what `yazi.toml`
says:

```toml
[mgr]
prepend_keymap = [
  { on = "<F3>", run = "plugin center-media-custom -- toggle-metadata", desc = "Toggle media metadata" },
  { on = "<F4>", run = "plugin center-media-custom -- toggle-preview", desc = "Toggle media image" },
  { on = "<F5>", run = "plugin center-media-custom -- reset", desc = "Reset media preview" },
]
```

The actions are `toggle-metadata`, `toggle-preview`, `hide-metadata`,
`hide-preview`, `show-metadata`, `show-preview` and `reset`. Several can be run
at once as flags, as in `plugin center-media-custom -- --show-preview --hide-metadata`.

Yazi's seek keys (`J` and `K` by default) scroll the metadata. Metadata that
does not fit in the pane ends in an ellipsis, as a hint that there is more to
scroll to, and stops as far above the bottom of the pane as the image starts
below its top. For a video the seek keys also move the thumbnail through the
video. For an audio or Adobe file with several pictures or layers they also
step through those, one per step, and go on past the end of the metadata until
the last one.

### Theme

The metadata uses the styles of Yazi's spotter, so changing them in
`theme.toml` changes the spotter as well:

```toml
[spot]
title   = { fg = "green" } # section headings such as General and Audio
tbl_col = { fg = "blue" }  # values
```

### Large files

Big Illustrator or Photoshop files may need more memory than Yazi allows image
tasks by default. If they show no image, raise the limit in `yazi.toml`:

```toml
[tasks]
image_alloc = 1073741824 # 1 GiB
```

## Limitations

- Only previews that go through this plugin are centered. Other previewers,
  including ones that draw images, are left alone.
- When the metadata is taller than half the pane, the image gets the top half
  and is centered in it. Metadata that still fits below the image can then sit
  a few rows below the middle of the pane.
- Changing the terminal font size invalidates the learned cell size. The next
  draw that is not clipped by the pane learns it again; until then images are
  drawn twice.
- Scrolling far past the end of the metadata in quick succession can leave the
  metadata showing from the top. Scrolling back up recovers it.
- iTerm2 on a Retina display shows images at half the size Yazi expects. Yazi
  takes its cell size from iTerm2 in points, but iTerm2 draws one image pixel
  to one screen pixel. The plugin reads the cell width in screen pixels once
  per session with `perl`, which macOS includes, and centers the image by the
  size it has on screen. Yazi still makes the image fit the room it is given
  in its own larger cells, so a wide image is drawn at about a third of the
  pane width once centered. Restart Yazi after moving the window to a display
  with another scale.

## Troubleshooting

`YAZI_LOG=debug yazi` logs one line per draw with the rect, the predicted size,
the drawn size, the ratio described under [Limitations](#limitations) and the
offset used:

```
center-media: rect 74x29, predicted 31x16, drawn 31x16, ratio 1, offset 21,6
```

If predicted and drawn keep disagreeing, the cell size is not being learned,
which happens when every image is large enough to fill the pane. Centering still
works in that case, it just costs a second draw.

If `mediainfo` was installed while Yazi was running, restart Yazi to get the
metadata.

## Development

The metadata handling and the image centering have tests that run outside
Yazi, against stubs of its Lua API and real `mediainfo` output. Run them with
Lua 5.5, the version Yazi runs plugins with:

```sh
lua tests/metadata.lua
lua tests/center.lua
lua tests/video.lua
```

A GitHub Actions workflow also runs the plugin inside Yazi against the tools
it depends on, on every change and weekly against their newest versions, to
catch an update that breaks it. [ci/README.md](ci/README.md) describes the
checks and how to run them locally.

## Credits

The media previewer is derived from
[mediainfo.yazi](https://github.com/boydaihungst/mediainfo.yazi) by Huy Hoang
(boydaihungst), which builds on earlier work by Lauri Niskanen. Both are
credited in [LICENSE](LICENSE), as the MIT License requires.

## License

MIT. See [LICENSE](LICENSE).
