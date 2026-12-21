// 公共样式与组件 —— 计算机系统导论（下）复习笔记
// ---------- 颜色 ----------
#let navy = rgb("#1F3864")
#let blue = rgb("#2E5C8A")
#let purple = rgb("#5B3A8E")
#let green = rgb("#2F6B4F")
#let red = rgb("#A33A2E")
#let amber = rgb("#8A5A00")
#let teal = rgb("#1F6F6B")

// ---------- 提示框（紧凑版） ----------
#let defn(title, body) = block(
  width: 100%, breakable: true, above: 0.55em, below: 0.55em,
  stroke: (left: 2.5pt + blue), fill: rgb("#EDF3FA"),
  inset: (x: 0.8em, y: 0.45em), radius: (right: 2pt),
)[#text(fill: navy, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[定义｜#title]#h(0.45em)#body]

#let thm(title, body) = block(
  width: 100%, breakable: true, above: 0.55em, below: 0.55em,
  stroke: (left: 2.5pt + purple), fill: rgb("#F4F0FA"),
  inset: (x: 0.8em, y: 0.45em), radius: (right: 2pt),
)[#text(fill: purple, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[结论｜#title]#h(0.45em)#body]

#let example(title, body) = block(
  width: 100%, breakable: true, above: 0.55em, below: 0.55em,
  stroke: (left: 2.5pt + green), fill: rgb("#F0F7F2"),
  inset: (x: 0.8em, y: 0.45em), radius: (right: 2pt),
)[#text(fill: green, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[例｜#title]#h(0.45em)#body]

#let note(title, body) = block(
  width: 100%, breakable: true, above: 0.5em, below: 0.5em,
  stroke: (left: 2.5pt + amber), fill: rgb("#FBF6EC"),
  inset: (x: 0.8em, y: 0.42em), radius: (right: 2pt),
)[#text(fill: amber, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[注｜#title]#h(0.45em)#body]

#let warn(title, body) = block(
  width: 100%, breakable: true, above: 0.5em, below: 0.5em,
  stroke: (left: 2.5pt + red), fill: rgb("#FBF0EE"),
  inset: (x: 0.8em, y: 0.42em), radius: (right: 2pt),
)[#text(fill: red, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[易错｜#title]#h(0.45em)#body]

#let insight(title, body) = block(
  width: 100%, breakable: true, above: 0.5em, below: 0.5em,
  stroke: (left: 2.5pt + teal), fill: rgb("#EEF8F6"),
  inset: (x: 0.8em, y: 0.42em), radius: (right: 2pt),
)[#text(fill: teal, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[理解｜#title]#h(0.45em)#body]

#let method(title, body) = block(
  width: 100%, breakable: true, above: 0.5em, below: 0.5em,
  stroke: (left: 2.5pt + navy), fill: rgb("#EDF3FA"),
  inset: (x: 0.8em, y: 0.42em), radius: (right: 2pt),
)[#text(fill: navy, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[方法｜#title]#h(0.45em)#body]

#let extend(title, body) = block(
  width: 100%, breakable: true, above: 0.5em, below: 0.5em,
  stroke: (left: 2.5pt + purple), fill: rgb("#F6F1FB"),
  inset: (x: 0.8em, y: 0.42em), radius: (right: 2pt),
)[#text(fill: purple, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[扩展｜#title]#h(0.45em)#body]

#let exam(title, body) = block(
  width: 100%, breakable: true, above: 0.5em, below: 0.5em,
  stroke: (1.5pt + red), fill: rgb("#FDF3F0"),
  inset: (x: 0.8em, y: 0.45em), radius: 3pt,
)[#text(fill: red, weight: "bold", font: ("Microsoft YaHei", "SimHei"))[重点｜#title]#h(0.45em)#body]

#let lvl(s) = box(
  fill: rgb("#FDE9D9"), inset: (x: 0.5em, y: 0.12em), radius: 2pt,
  text(size: 8.2pt, fill: red, weight: "bold")[#s],
)

#let tag(t) = box(
  fill: rgb("#FDE9D9"), inset: (x: 0.42em, y: 0.1em), radius: 2pt,
  text(size: 8.2pt, fill: red, weight: "bold")[#t],
)

#let keyeq(body) = block(
  width: 100%, above: 0.45em, below: 0.45em, inset: (x: 0.7em, y: 0.38em),
  fill: rgb("#F7F9FC"), stroke: (top: 0.4pt + rgb("#C9D3E0"), bottom: 0.4pt + rgb("#C9D3E0")),
)[#body]

#let hl(body) = highlight(fill: rgb("#FFE066"), extent: 2pt, body)
#let key(body) = text(fill: rgb("#C00000"), weight: "bold")[#body]

// ---------- 语义标签 ----------
#let lb(name, color, fill) = box(
  fill: fill, inset: (x: 0.38em, y: 0.08em), radius: 2pt,
  text(size: 7.8pt, weight: "bold", fill: color, font: ("Microsoft YaHei", "SimHei"))[#name],
)
#let lmust = lb("必背", teal, rgb("#E3F4F0"))
#let lcalc = lb("必算", navy, rgb("#E6EDF7"))
#let lprove = lb("必证", purple, rgb("#EFE8F8"))
#let lunder = lb("理解", blue, rgb("#EAF1F8"))
#let lerr = lb("易错", red, rgb("#FBE9E6"))
#let lext = lb("扩展", purple, rgb("#F1EAF8"))

// 章首统一导航块：核心问题 / 知识树 / 考试映射 / 前置依赖
#let chhead(question, tree, must, calc, prove, understand, pre) = block(
  width: 100%, breakable: true, above: 0.5em, below: 0.85em,
  fill: rgb("#F3F6FA"), stroke: (left: 3pt + navy),
  inset: (x: 0.85em, y: 0.6em), radius: (right: 3pt),
)[
  #set par(first-line-indent: 0em, leading: 0.72em)
  #text(size: 9.6pt)[
    #text(size: 9.4pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[核心问题]#h(0.4em) #question \
    #text(size: 9.4pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[知识树]#h(0.4em) #tree \
    #text(size: 9.4pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[前置依赖]#h(0.4em) #pre
  ]
  #v(0.25em)
  #table(
    columns: (auto, 1fr), stroke: none, inset: (x: 0.3em, y: 0.22em),
    align: (left, left),
    [#lmust], [#must],
    [#lcalc], [#calc],
    [#lprove], [#prove],
    [#lunder], [#understand],
  )
]

// 章末统一收束：一页速记 + 题型索引 + 5 道自测（含小字答案）
#let chsend(summary, patterns, quiz, answers) = block(
  width: 100%, breakable: true, above: 0.7em, below: 0.4em,
  stroke: (top: 1pt + navy, bottom: 0.5pt + rgb("#C9D3E0")),
  inset: (x: 0.8em, y: 0.55em), fill: rgb("#FAFBFD"),
)[
  #set par(first-line-indent: 0em, leading: 0.7em)
  #text(size: 11pt, weight: "bold", fill: navy, font: ("Microsoft YaHei", "SimHei"))[一页速记]#h(0.5em) #text(size: 9.8pt)[#summary]
  #v(0.3em)
  #text(size: 10pt, weight: "bold", fill: navy)[题型索引]#h(0.4em) #patterns
  #v(0.3em)
  #text(size: 10pt, weight: "bold", fill: navy)[5 道自测]#h(0.4em) #quiz
  #v(0.15em)
  #text(size: 8.2pt, fill: rgb("#5B6B80"))[答案：#answers]
]

#let chapterintro(body) = chhead([#body], [], [], [], [], [], [])
#let figbox(title, body) = block(
  width: 100%, breakable: true, above: 0.5em, below: 0.5em,
  stroke: 0.5pt + rgb("#C9D3E0"), fill: rgb("#FCFDFF"),
  inset: (x: 0.65em, y: 0.42em), radius: 3pt,
)[
  #set par(first-line-indent: 0em)
  #align(center)[#text(size: 8.6pt, weight: "bold", fill: blue)[#title]]
  #v(0.18em)
  #body
]
#let step(n) = box(
  fill: navy, inset: (x: 0.45em, y: 0.08em), radius: 2pt,
  text(size: 8.2pt, fill: white, weight: "bold")[#n],
)
