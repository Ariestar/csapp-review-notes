// 公共样式与组件 —— 计算机系统导论（下）复习笔记
// ---------- 颜色 ----------
#let navy = rgb("#1F3864")
#let blue = rgb("#2E5C8A")
#let purple = rgb("#5B3A8E")
#let green = rgb("#2F6B4F")
#let red = rgb("#A33A2E")
#let amber = rgb("#8A5A00")
#let teal = rgb("#1F6F6B")

// ---------- 提示框 ----------
#let defn(title, body) = block(
  width: 100%, breakable: true, above: 0.75em, below: 0.75em,
  stroke: (left: 3pt + blue), fill: rgb("#EDF3FA"),
  inset: (x: 0.9em, y: 0.6em), radius: (right: 3pt),
)[#text(fill: navy, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[定义｜#title]#h(0.5em)#body]

#let thm(title, body) = block(
  width: 100%, breakable: true, above: 0.75em, below: 0.75em,
  stroke: (left: 3pt + purple), fill: rgb("#F4F0FA"),
  inset: (x: 0.9em, y: 0.6em), radius: (right: 3pt),
)[#text(fill: purple, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[结论｜#title]#h(0.5em)#body]

#let example(title, body) = block(
  width: 100%, breakable: true, above: 0.75em, below: 0.75em,
  stroke: (left: 3pt + green), fill: rgb("#F0F7F2"),
  inset: (x: 0.9em, y: 0.6em), radius: (right: 3pt),
)[#text(fill: green, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[例｜#title]#h(0.5em)#body]

#let note(title, body) = block(
  width: 100%, breakable: true, above: 0.7em, below: 0.7em,
  stroke: (left: 3pt + amber), fill: rgb("#FBF6EC"),
  inset: (x: 0.9em, y: 0.55em), radius: (right: 3pt),
)[#text(fill: amber, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[注｜#title]#h(0.5em)#body]

#let warn(title, body) = block(
  width: 100%, breakable: true, above: 0.7em, below: 0.7em,
  stroke: (left: 3pt + red), fill: rgb("#FBF0EE"),
  inset: (x: 0.9em, y: 0.55em), radius: (right: 3pt),
)[#text(fill: red, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[易错｜#title]#h(0.5em)#body]

#let insight(title, body) = block(
  width: 100%, breakable: true, above: 0.7em, below: 0.7em,
  stroke: (left: 3pt + teal), fill: rgb("#EEF8F6"),
  inset: (x: 0.9em, y: 0.55em), radius: (right: 3pt),
)[#text(fill: teal, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[理解｜#title]#h(0.5em)#body]

#let method(title, body) = block(
  width: 100%, breakable: true, above: 0.7em, below: 0.7em,
  stroke: (left: 3pt + navy), fill: rgb("#EDF3FA"),
  inset: (x: 0.9em, y: 0.55em), radius: (right: 3pt),
)[#text(fill: navy, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[方法｜#title]#h(0.5em)#body]

#let extend(title, body) = block(
  width: 100%, breakable: true, above: 0.7em, below: 0.7em,
  stroke: (left: 3pt + purple), fill: rgb("#F6F1FB"),
  inset: (x: 0.9em, y: 0.55em), radius: (right: 3pt),
)[#text(fill: purple, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[扩展｜#title]#h(0.5em)#body]

#let exam(title, body) = block(
  width: 100%, breakable: true, above: 0.7em, below: 0.7em,
  stroke: (2pt + red), fill: rgb("#FDF3F0"),
  inset: (x: 0.9em, y: 0.6em), radius: 3pt,
)[#text(fill: red, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[重点｜#title]#h(0.5em)#body]

#let lvl(s) = box(
  fill: rgb("#FDE9D9"), inset: (x: 0.5em, y: 0.15em), radius: 2pt,
  text(size: 8.5pt, fill: red, weight: "bold")[#s],
)

#let tag(t) = box(
  fill: rgb("#FDE9D9"), inset: (x: 0.45em, y: 0.12em), radius: 2pt,
  text(size: 8.5pt, fill: red, weight: "bold")[#t],
)

#let keyeq(body) = block(
  width: 100%, above: 0.55em, below: 0.55em, inset: (x: 0.8em, y: 0.45em),
  fill: rgb("#F7F9FC"), stroke: (top: 0.4pt + rgb("#C9D3E0"), bottom: 0.4pt + rgb("#C9D3E0")),
)[#body]

#let hl(body) = highlight(fill: rgb("#FFE066"), extent: 2pt, body)
#let key(body) = text(fill: rgb("#C00000"), weight: "bold")[#body]
#let ul(body) = underline(stroke: 1pt + rgb("#C00000"), body)

// 章首“本章主线”条幅
#let chapterintro(body) = block(
  width: 100%, fill: rgb("#F3F6FA"), stroke: (left: 3pt + navy),
  inset: 1em, radius: (right: 3pt), breakable: true,
)[#set par(first-line-indent: 0em); #set text(size: 9.8pt); #body]

// 图示框：标题 + 任意内容
#let figbox(title, body) = block(
  width: 100%, breakable: true, above: 0.7em, below: 0.7em,
  stroke: 0.5pt + rgb("#C9D3E0"), fill: rgb("#FCFDFF"),
  inset: (x: 0.7em, y: 0.55em), radius: 3pt,
)[
  #set par(first-line-indent: 0em)
  #align(center)[#text(size: 8.8pt, weight: "bold", fill: blue)[#title]]
  #v(0.25em)
  #body
]

// 步骤编号小标签
#let step(n) = box(
  fill: navy, inset: (x: 0.45em, y: 0.1em), radius: 2pt,
  text(size: 8.5pt, fill: white, weight: "bold")[#n],
)
