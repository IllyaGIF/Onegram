#include "style/ua_stylesheet.h"

namespace mh::style {

namespace {

constexpr char kUserAgentStyleSheet[] = R"CSS(
html, address, blockquote, body, center, dialog, div, figure, figcaption, footer, form, header, hr, legend, listing, main, p, plaintext, pre, search, xmp, article, aside, h1, h2, h3, h4, h5, h6, hgroup, nav, section, dir, dd, dl, dt, menu, ol, ul, details, summary, fieldset, optgroup, frameset, frame, layer { display: block; }
area, base, basefont, datalist, head, link, meta, noembed, noframes, param, rp, script, style, template, title { display: none; }
[hidden]:not([hidden=until-found i]):not(embed) { display: none; }
embed[hidden] { display: inline; height: 0; width: 0; }
input[type=hidden i] { display: none !important; }
@media (scripting) { noscript { display: none !important; } }
html { color: CanvasText; }
body { margin: 8px; }
dialog:not([open]) { display: none; }
dialog { position: absolute; inset-inline-start: 0; inset-inline-end: 0; width: fit-content; height: fit-content; margin: auto; border: solid; padding: 1em; background-color: Canvas; color: CanvasText; }
dialog:modal { position: fixed; overflow: auto; inset-block: 0; max-width: calc(100% - 6px - 2em); max-height: calc(100% - 6px - 2em); }
dialog::backdrop { position: fixed; top: 0; right: 0; bottom: 0; left: 0; background: rgba(0, 0, 0, 0.1); }
[popover]:not(:popover-open):not(dialog[open]) { display: none; }
dialog:popover-open { display: block; }
:popover-open::backdrop { position: fixed; top: 0; right: 0; bottom: 0; left: 0; pointer-events: none !important; background-color: transparent; }
[popover] { position: fixed; inset: 0; width: fit-content; height: fit-content; margin: auto; border: solid; padding: 0.25em; overflow: auto; color: CanvasText; background-color: Canvas; }
slot { display: contents; }
blockquote, figure, listing, p, plaintext, pre, xmp { margin-block: 1em; }
blockquote, figure { margin-inline: 40px; }
address { font-style: italic; }
listing, plaintext, pre, xmp { font-family: monospace; white-space: pre; }
pre[wrap] { white-space: pre-wrap; }
center { text-align: -webkit-center; }
cite, dfn, em, i, var { font-style: italic; }
b, strong { font-weight: bolder; }
code, kbd, samp, tt { font-family: monospace; }
big { font-size: larger; }
small { font-size: smaller; }
sub { vertical-align: sub; }
sup { vertical-align: super; }
sub, sup { font-size: smaller; }
ruby { display: ruby; }
rt { display: ruby-text; }
:link { color: LinkText; }
:visited { color: VisitedText; }
:link:active, :visited:active { color: ActiveText; }
:link, :visited { text-decoration: underline; cursor: pointer; }
:focus-visible { outline: auto 1px -webkit-focus-ring-color; }
mark { background-color: Mark; color: MarkText; }
abbr[title], acronym[title] { text-decoration: dotted underline; }
ins, u { text-decoration: underline; }
del, s, strike { text-decoration: line-through; }
q::before { content: open-quote; }
q::after { content: close-quote; }
nobr { white-space: nowrap; }
nobr wbr { white-space: normal; }
br[clear=left i] { clear: left; }
br[clear=right i] { clear: right; }
br[clear=all i], br[clear=both i] { clear: both; }
[dir]:dir(ltr), bdi:dir(ltr), input[type=tel i]:dir(ltr) { direction: ltr; }
[dir]:dir(rtl), bdi:dir(rtl) { direction: rtl; }
address, blockquote, center, div, figure, figcaption, footer, form, header, hr, legend, listing, main, p, plaintext, pre, search, summary, xmp, article, aside, h1, h2, h3, h4, h5, h6, hgroup, nav, section, table, caption, colgroup, col, thead, tbody, tfoot, tr, td, th, dir, dd, dl, dt, menu, ol, ul, li, bdi, output, [dir=ltr i], [dir=rtl i], [dir=auto i] { unicode-bidi: isolate; }
bdo, bdo[dir] { unicode-bidi: isolate-override; }
input[dir=auto i]:is([type=search i], [type=tel i], [type=url i], [type=email i]), textarea[dir=auto i], pre[dir=auto i] { unicode-bidi: plaintext; }
h1 { margin-block: 0.67em; font-size: 2em; }
h2 { margin-block: 0.83em; font-size: 1.5em; }
h3 { margin-block: 1em; font-size: 1.17em; }
h4 { margin-block: 1.33em; font-size: 1em; }
h5 { margin-block: 1.67em; font-size: 0.83em; }
h6 { margin-block: 2.33em; font-size: 0.67em; }
h1, h2, h3, h4, h5, h6 { font-weight: bold; }
li { display: list-item; }
dir, dl, menu, ol, ul { margin-block: 1em; }
:is(dir, dl, menu, ol, ul) :is(dir, dl, menu, ol, ul) { margin-block: 0; }
dd { margin-inline-start: 40px; }
dir, menu, ol, ul { padding-inline-start: 40px; }
ol, ul, menu { counter-reset: list-item; }
ol { list-style-type: decimal; }
dir, menu, ul { list-style-type: disc; }
:is(dir, menu, ol, ul) :is(dir, menu, ul) { list-style-type: circle; }
:is(dir, menu, ol, ul) :is(dir, menu, ol, ul) :is(dir, menu, ul) { list-style-type: square; }
table { display: table; box-sizing: border-box; border-spacing: 2px; border-collapse: separate; text-indent: initial; border-color: gray; }
caption { display: table-caption; text-align: -webkit-center; }
colgroup, colgroup[hidden] { display: table-column-group; }
col, col[hidden] { display: table-column; }
thead, thead[hidden] { display: table-header-group; }
tbody, tbody[hidden] { display: table-row-group; }
tfoot, tfoot[hidden] { display: table-footer-group; }
tr, tr[hidden] { display: table-row; }
td, th { display: table-cell; }
colgroup[hidden], col[hidden], thead[hidden], tbody[hidden], tfoot[hidden], tr[hidden] { visibility: collapse; }
td, th { padding: 1px; }
th { font-weight: bold; text-align: -internal-center; }
thead, tbody, tfoot, table > tr { vertical-align: middle; }
tr, td, th { vertical-align: inherit; }
thead, tbody, tfoot, tr { border-color: inherit; }
hr { color: gray; border-style: inset; border-width: 1px; margin-block: 0.5em; margin-inline: auto; overflow: hidden; }
fieldset { margin-inline: 2px; border: groove 2px ThreeDFace; padding-block: 0.35em 0.625em; padding-inline: 0.75em; min-inline-size: min-content; }
legend { padding-inline: 2px; }
iframe { border: 2px inset; }
video { object-fit: contain; }
img, video, canvas, iframe, embed, object, svg { overflow: clip; }
svg symbol { overflow: hidden; }
svg:not(:root) { overflow: hidden; }
details > summary:first-of-type { display: list-item; counter-increment: list-item 0; list-style: disclosure-closed inside; }
details[open] > summary:first-of-type { list-style-type: disclosure-open; }
marquee { display: inline-block; text-align: initial; overflow: hidden !important; }
optgroup { font-weight: bolder; }
option { display: block; padding-inline: 2px 1px; min-block-size: 1.2em; white-space: nowrap; }
input, select, button, textarea { letter-spacing: initial; word-spacing: initial; line-height: initial; text-transform: initial; text-indent: initial; text-shadow: initial; appearance: auto; }
input, textarea, select, button { margin: 0; font: 13.333px system-ui; color: FieldText; }
input:not([type=image i], [type=range i], [type=checkbox i], [type=radio i]) { overflow: clip !important; }
input, select, textarea { text-align: initial; }
input:is([type=reset i], [type=button i], [type=submit i]), button { text-align: center; }
input, button { display: inline-block; }
input[type=hidden i], input[type=file i], input[type=image i] { appearance: none; }
input:is([type=radio i], [type=checkbox i], [type=reset i], [type=button i], [type=submit i], [type=color i], [type=search i]), select, button { box-sizing: border-box; }
input { padding: 1px 2px; border: 2px inset ButtonBorder; background-color: Field; cursor: text; }
input:is([type=checkbox i], [type=radio i]) { margin: 3px 3px 3px 4px; padding: initial; border: initial; background-color: initial; cursor: default; box-sizing: border-box; width: 13px; height: 13px; }
input[type=radio i] { margin: 3px 3px 0 5px; }
input:is([type=reset i], [type=button i], [type=submit i]), button { padding: 1px 6px; border: 2px outset ButtonBorder; background-color: ButtonFace; color: ButtonText; cursor: default; }
input[type=range i] { appearance: auto; background-color: initial; width: 129px; margin: 2px; padding: initial; border: initial; cursor: default; color: #101010; }
input[type=color i] { width: 50px; height: 27px; border: 1px solid ButtonBorder; padding: 1px 2px; background-color: ButtonFace; cursor: default; }
input:is([type=file i], [type=image i]) { border: initial; padding: initial; background-color: initial; cursor: default; }
input[type=file i] { color: inherit; text-align: start; white-space: pre; text-overflow: ellipsis; }
textarea { display: inline-block; white-space: pre-wrap; overflow-wrap: break-word; resize: auto; cursor: text; padding: 2px; border: 1px solid ButtonBorder; background-color: Field; font-family: monospace; overflow: auto; }
textarea:disabled { color: #888; }
select { display: inline-block; box-sizing: border-box; border: 1px solid ButtonBorder; border-radius: 0; background-color: Field; cursor: default; white-space: pre; }
select:is([multiple], [size]) { overflow-x: hidden; overflow-y: scroll; }
meter, progress { display: inline-block; appearance: auto; box-sizing: border-box; vertical-align: -0.2em; inline-size: 10em; block-size: 1em; }
meter { inline-size: 5em; }
::placeholder { color: #757575; }
::marker { unicode-bidi: isolate; font-variant-numeric: tabular-nums; white-space: pre; text-transform: none; }
::selection { background-color: Highlight; color: HighlightText; }
::backdrop { position: fixed; inset: 0; }
::cue { background-color: rgba(0, 0, 0, .8); line-height: normal; }
::file-selector-button { display: inline-block; box-sizing: border-box; text-align: center; padding: 1px 6px; border: 2px outset ButtonBorder; background-color: ButtonFace; color: ButtonText; margin-inline-end: 4px; }
:disabled::file-selector-button { color: GrayText; }
*|*:not(:root):fullscreen { object-fit: contain; position: fixed !important; inset: 0 !important; margin: 0 !important; box-sizing: border-box !important; min-width: 0 !important; max-width: none !important; min-height: 0 !important; max-height: none !important; width: 100% !important; height: 100% !important; transform: none !important; }
:root:-webkit-full-screen-ancestor { overflow: hidden !important; }
iframe:fullscreen { border: none !important; padding: 0 !important; }
*|*:not(:root):fullscreen::backdrop { background: black; }
)CSS";

constexpr char kQuirksStyleSheet[] = R"CSS(
table { font-weight: initial; font-style: initial; font-variant: initial; font-size: initial; line-height: initial; white-space: initial; text-align: initial; }
img[align=left i] { margin-right: 3px; }
img[align=right i] { margin-left: 3px; }
li { list-style-position: inside; }
li :is(dir, menu, ol, ul) { list-style-position: outside; }
:is(dir, menu, ol, ul) :is(dir, menu, ol, ul, li) { list-style-position: unset; }
form { margin-block-end: 1em; }
)CSS";

}

StringView userAgentStyleSheet()
{
    return StringView(kUserAgentStyleSheet, sizeof(kUserAgentStyleSheet) - 1);
}

StringView quirksStyleSheet()
{
    return StringView(kQuirksStyleSheet, sizeof(kQuirksStyleSheet) - 1);
}

}
