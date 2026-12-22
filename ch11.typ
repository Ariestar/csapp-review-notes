#import "template.typ": *

= 第 11 章 网络编程 <ch11>

#chhead(
  [跨主机的进程如何通信？套接字 API 的固定调用顺序是什么？HTTP 报文与 Tiny 服务器如何工作？],
  [客户端-服务器事务：`getaddrinfo -> socket -> bind -> listen -> accept -> rio_readlineb/rio_writen -> close`；套接字=文件描述符+IP:port 端点；HTTP 纯文本请求/响应 + 状态码；Tiny 静态 `mmap` / 动态 CGI `fork+QUERY_STRING+dup2`],
  [网络分层与封装、IP 32 位/大端/DNS、端口与 socket pair、`sockaddr_in`、六个核心函数、监听 vs 已连接描述符、HTTP 请求/响应行与状态码、Tiny/CGI 流程],
  [端口/socket pair 判断、`open/accept/close` fd 引用计数、`fork` 并发服务器父子关 fd、HTTP 报文与 `Content-Length`、实验 httpserver 状态码],
  [解释为什么 `fork` 并发服务器父关 `connfd`/子关 `listenfd`、为什么 `SIGCHLD` 要 `SA_RESTART`、为什么忽略 `SIGPIPE`、为什么慢客户端会阻塞迭代服务器],
  [`getaddrinfo` 链表/hints、协议无关代码、代理服务器、HTTP/2/3 演进、C10K],
  [第 8 章 fork/SIGCHLD/信号、第 10 章 RIO/fd 共享/dup2；C 字符串与字节序]
)

#thm("四步事务与分层结论")[
  服务器管理资源；客户端发送请求 $->$ 服务器处理（访问资源）$->$ 服务器响应 $->$ 客户端处理响应。两者都是主机上的#hl[进程]。\
  网络分层：#hl[SAN]（机房）$->$ #hl[LAN]（楼/校园，以太网段/hub、网桥/交换机）$->$ #hl[WAN]（国家/世界）$->$ #hl[internet]（路由器互连异构网络）；#hl[Internet] 基于 TCP/IP。协议两件事：#hl[命名方案]（统一地址）+ #hl[交付机制]（分组 header+payload）；封装：应用数据 $->$ 加 PH 成互联网包 $->$ 加 FH 成 LAN 帧，路由器换帧头逐跳转发。
]


#thm("四步事务与分层结论")[
  服务器管理资源；客户端发送请求 $->$ 服务器处理（访问资源）$->$ 服务器响应 $->$ 客户端处理响应。两者都是主机上的#hl[进程]。\
  网络分层：#hl[SAN]（机房）$->$ #hl[LAN]（楼/校园，以太网段/hub、网桥/交换机）$->$ #hl[WAN]（国家/世界）$->$ #hl[internet]（路由器互连异构网络）；#hl[Internet] 基于 TCP/IP。协议两件事：#hl[命名方案]（统一地址）+ #hl[交付机制]（分组 header+payload）；封装：应用数据 $->$ 加 PH 成互联网包 $->$ 加 FH 成 LAN 帧，路由器换帧头逐跳转发。
]
== 11.1 客户端-服务器模型与网络基础

#defn("客户端-服务器事务（Client-Server Transaction）")[
  大多数网络应用基于客户端-服务器模型：一个#strong[服务器进程]管理某种资源，一个或多个#strong[客户端进程]请求服务（自动售货机类比）。一次事务四步：
  #align(center)[
    #text(size: 9.2pt)[#step(1) 客户端发请求 $->$ #step(2) 服务器处理请求（访问资源）$->$ #step(3) 服务器发响应 $->$ #step(4) 客户端处理响应]
  ]
  客户端与服务器都是运行在#hl[主机（host）]上的#hl[进程]，可能在同一台主机也可能在不同主机。
]

#figbox("图 11-1 网络主机的硬件组织")[
  CPU 芯片（寄存器、ALU、MI）$<->$ 系统总线 $<->$ 内存总线 $<->$ I/O 桥 $<->$ I/O 总线（扩展槽：磁盘控制器 $->$ 磁盘、图形适配器 $->$ 显示器、USB 控制器 $->$ 鼠标/键盘、#hl[网络适配器] $->$ 网络）。网络适配器负责把主机接入网络，是网卡/NIC 的核心。
]

#method("计算机网络的分层（从最小到最大）")[
  + #strong[SAN（System Area Network，系统区域网）]：跨集群或机房，如交换式以太网、Quadrics QSW。
  + #strong[LAN（Local Area Network，局域网）]：跨一座楼或校园，最典型是以太网（Ethernet）。\
    #strong[以太网段（Ethernet segment）]：主机经双绞线连到#hl[集线器（hub）]，跨房间/楼层；每块适配器有唯一 48 位 #hl[MAC 地址]（如 `00:16:ea:e3:54:e6`）；主机以#hl[帧（frame）]为单位发送比特；hub 把每个端口收到的比特#hl[逐位复制]到所有其他端口——每台主机都看到每个比特。\
    #strong[桥接以太网（bridged Ethernet）]：用#hl[网桥（bridge，交换机 switch）]替代 hub，网桥学习哪些主机在哪个端口，按需选择性转发（不广播），可跨楼/校园；概念上常简化画成“所有主机挂在一根线上”。
  + #strong[WAN（Wide Area Network，广域网）]：跨国家/世界，通常高速点对点电话线。
  + #strong[internet（互联网，小写 i）]：多个#hl[不兼容的 LAN] 通过#hl[路由器（router）]互连；路由器把一种网络协议转换成另一种。逻辑上无固定拓扑，包可走不同路径（逐跳 hopping）。
  + #strong[Internet（因特网，大写 I）]：#hl[TCP/IP 协议族] 构成的全球最大 internet。
]

#note("协议（Protocol）做两件事")[
  协议是主机和路由器在跨网络传输数据时共同遵守的#hl[规则集合]，抹平不同网络的差异。#key[两件核心事]：① #strong[命名方案]：统一的地址格式，每台主机/路由器至少一个互联网地址唯一标识；② #strong[交付机制]：定义标准传输单元#hl[分组（packet）]，由#hl[首部 header]（包大小、源/目的地址等）与#hl[负载 payload]（数据比特）组成。\
  #strong[封装（Encapsulation）]：发送时在数据前面逐层加首部：应用数据 $->$ 加互联网包首部 PH 成互联网包 $->$ 加 LAN 帧首部 FH 成 LAN 帧；路由器收到后剥掉 LAN1 帧头、保留 PH，再套上 LAN2 帧头 FH2 转发；目的主机层层剥掉，最终得到原始数据。其他未展开的问题：分片（不同最大帧长）、路由选择、拓扑变化、丢包——属于计算机网络课程。
]

#defn("全球 IP 互联网（TCP/IP 协议族）")[
  + #strong[IP（Internet Protocol）]：提供#hl[主机到主机]的基础命名方案与#hl[不可靠]的分组（数据报）交付能力。
  + #strong[UDP（Unreliable Datagram Protocol）]：在 IP 之上提供#hl[进程到进程]的#hl[不可靠]数据报交付。
  + #strong[TCP（Transmission Control Protocol）]：在 IP 之上提供#hl[进程到进程]的#hl[可靠字节流]（经连接）。
  应用通过 #hl[Unix 文件 I/O] 与 #hl[套接字接口（sockets interface）]的系统调用（混合使用）访问 TCP/IP。程序员的互联网视图三要素：① 主机映射到 32 位 IP 地址；② IP 地址映射到域名；③ 一个主机上的进程可以与另一个主机上的进程通过连接通信。\
  IPv4 用 32 位地址；IPv6（IETF 1996）用 128 位地址，设计为后继，但目前大量流量仍走 IPv4（部署双栈、协议无关代码）。
]

== 11.2 IP 地址、域名与连接

#defn("IP 地址与点分十进制")[
  32 位 IP 地址存在 `struct in_addr { uint32_t s_addr; }` 中；IP 地址与端口号在内存中总是以#hl[网络字节序（大端序 network byte order, big-endian）]存放（任何在网络首部传输的整数都如此）。点分十进制：每个字节写成十进制、用点分隔，如 `0x8002C2F2 = 128.2.194.242`。用 `getaddrinfo` 与 `getnameinfo` 在字符串与二进制地址之间转换。
]

#figbox("图 11-2 DNS 域名层次与映射性质")[
  未命名根 $->$ 一级域（`.net`、`.edu`、`.gov`、`.com`）$->$ 二级域（`cmu`、`berkeley`、`mit`、`amazon`）$->$ 三级域（`cs`、`ece`、`www`、`ics`、`pdl`）$->$ 主机（`whaleshark`、`www`）。\
  DNS（Domain Naming System）：全球分布式数据库，维护 IP 与域名的映射；一个#hl[主机条目]（host entry）是域名集合与 IP 地址集合之间的一个等价类。#key[映射性质]（用 `nslookup` 观察）：\
  ① 每个主机有本地域名 `localhost` 恒映射到回环地址 `127.0.0.1`；`hostname` 查本机真实域名。\
  ② 一对一：`whaleshark.ics.cs.cmu.edu -> 128.2.210.175`。\
  ③ 多域名 $->$ 同一 IP：`cs.mit.edu` 与 `eecs.mit.edu` 都 $->$ `18.62.1.6`。\
  ④ 多域名 $->$ 多 IP：`twitter.com` 返回多个地址；一个域名可映射到多台服务器实现负载均衡。\
  ⑤ 合法域名可能没有 A 记录（`nslookup ics.cs.cmu.edu` 报 No answer）。`cs.cmu.edu` 等价于 `cs.cmu.edu.ics.cs.cmu.edu` 之类短名约定。
]

#defn("连接（Connection）与套接字地址")[
  客户端与服务器通过连接发送#hl[字节流]。每条连接是：\
  + #strong[点对点（point-to-point）]：连接一对进程；\
  + #strong[全双工（full-duplex）]：数据可同时在两个方向流动；\
  + #strong[可靠（reliable）]：源发送的字节流最终按原顺序被目的接收。\
  #strong[套接字（socket）]是连接的端点；#strong[套接字地址]是 `IP地址:端口` 对。端口是 16 位整数，用于标识主机上的进程/服务：#hl[临时端口（ephemeral port）]由客户端内核在发起连接时自动分配；#hl[熟知端口（well-known port）]永久分配给服务（echo 7、ssh 22、smtp 25、http 80；映射在 `/etc/services`）。\
  一条连接由两端的套接字地址唯一标识——#hl[套接字对（socket pair）] `(cliaddr:cliport, servaddr:servport)`，例如 `(128.2.194.242:51213, 208.216.181.15:80)`：客户端 128.2.194.242 的内核分配临时端口 51213，服务器 208.216.181.15 监听熟知端口 80。同一主机上 80 端口（Web 服务）与 7 端口（echo 服务）由套接字地址中的端口区分。
]

== 11.3 套接字接口

#defn("套接字（Socket）")[
  套接字接口是一组与 Unix I/O 配合使用的系统级函数，20 世纪 80 年代初随 Berkeley Unix 诞生，所有现代系统（Unix/Linux/Windows/macOS/Android/iOS）都支持。\
  对内核：套接字是#hl[通信的端点]；对应用：套接字是#hl[一个文件描述符]，可像文件一样读写网络。客户端与服务器通过读写套接字描述符通信。与普通文件 I/O 的唯一主要区别在于“如何打开套接字描述符”。
]

#note("套接字地址结构：通用与 IPv4 专用")[
  ```c
  /* 通用套接字地址：用于 connect、bind、accept 的地址参数 */
  struct sockaddr {
      uint16_t sa_family;    /* 协议族 */
      char     sa_data[14];  /* 地址数据 */
  };
  typedef struct sockaddr SA;   /* Stevens 约定：方便强制转换 */
  ```
  ```c
  /* IPv4 专用套接字地址 */
  struct sockaddr_in {
      uint16_t       sin_family;  /* 协议族，恒为 AF_INET */
      uint16_t       sin_port;    /* 端口号（网络字节序） */
      struct in_addr sin_addr;    /* IP 地址（网络字节序） */
      unsigned char  sin_zero[8]; /* 填充到 struct sockaddr 大小 */
  };
  ```
  传给 `connect/bind/accept` 时必须把 `struct sockaddr_in *` #hl[强制类型转换]为 `struct sockaddr *`（C 语言当时没有 `void *`；这样接口通用）。
]

#figbox("图 11-3 客户端/服务器会话的套接字函数调用序列（必须背）")[
  #table(
    columns: (0.7fr, 1.65fr, 1.65fr, 0.7fr),
    align: (center, left, left, center),
    stroke: none,
    [阶段], [服务器（server）], [客户端（client）], [说明],
    [1 启动], [`open_listenfd(port)`：`getaddrinfo -> socket -> setsockopt -> bind -> listen`], [`open_clientfd(host, port)`：`getaddrinfo -> socket -> connect`], [server 先启动，阻塞在 `accept`],
    [2 连接], [`accept(listenfd, &clientaddr, &clientlen)` 阻塞等待], [`connect(clientfd, servaddr, addrlen)` 发起连接请求], [三次握手建立连接],
    [3 交换], [`rio_readlineb` 读请求 / `rio_writen` 写响应], [`rio_writen` 写请求 / `rio_readlineb` 读响应], [读写已连接描述符 `connfd`/`clientfd`],
    [4 断开], [`close(connfd)`（回到 `accept` 等下一个）], [`close(clientfd)` 触发服务器读到 EOF], [连接关闭],
  )
  #align(center)[#text(size: 8.8pt, fill: rgb("#7A8699"))[服务器先调用 `getaddrinfo` 生成监听地址（`AI_PASSIVE`），客户端也调用 `getaddrinfo` 生成服务器地址]]
]

#method("六个核心套接字函数逐个说清")[
  + `int socket(int domain, int type, int protocol)`：创建#hl[套接字描述符]；`AF_INET` 表示 32 位 IPv4 地址；`SOCK_STREAM` 表示该套接字是连接的端点（TCP）。示例 `int clientfd = Socket(AF_INET, SOCK_STREAM, 0);`。最佳实践是用 `getaddrinfo` 自动填这三个参数，使代码协议无关。
  + `int bind(int sockfd, SA *addr, socklen_t addrlen)`：#hl[服务器]用，把套接字描述符与服务器的套接字地址（IP+端口）绑定；之后读 `sockfd` 就是从该端点连接上到达的字节，写 `sockfd` 就沿该连接发出。
  + `int listen(int sockfd, int backlog)`：#hl[服务器]用，把 `sockfd` 从#hl[主动套接字]（默认，用于客户端）转换为#hl[监听套接字]，可接受客户端连接请求；`backlog` 是内核在拒绝前可排队等待处理的未完成连接请求数的提示。
  + `int accept(int listenfd, SA *addr, socklen_t *addrlen)`：#hl[服务器]用，等待监听套接字上到来连接请求；阻塞直到有请求；接收后把客户端套接字地址填入 `addr`、地址长度填入 `addrlen`；返回#hl[已连接描述符 connfd]，用于与客户端通信（Unix I/O）。
  + `int connect(int clientfd, SA *addr, socklen_t addrlen)`：#hl[客户端]用，试图与 `addr` 处的服务器建立连接；连接成功后 `clientfd` 就绪可读写；连接由套接字对 `(x:y, addr.sin_addr:addr.sin_port)` 刻画（$x$ 客户端地址，$y$ 内核分配的临时端口）。
  + `int close(int fd)`：关闭连接；服务器关闭 `connfd` 通知客户端 EOF；客户端关闭 `clientfd` 通知服务器 EOF。
]

#note("监听描述符 vs 已连接描述符（为什么区分）")[
  #strong[监听描述符]：客户端连接请求的端点，服务器启动时创建一次，存在整个服务器生命周期；#strong[已连接描述符]：客户端与服务器之间连接的端点，服务器每 `accept` 一个新请求就创建一个新的，只在该客户端服务期间存在。区分它们让服务器可以同时管理许多连接（例如每个请求 `fork` 一个子进程处理，父进程继续 `accept`）。\
  `accept` 图示：① 服务器阻塞在 `accept(listenfd)`；② 客户端调用 `connect` 发连接请求并阻塞；③ 服务器 `accept` 返回 `connfd`，客户端 `connect` 返回，clientfd 与 connfd 之间连接建立。
]

=== getaddrinfo 与辅助函数

#defn("`getaddrinfo`：现代主机/服务转换")[
  `int getaddrinfo(const char *host, const char *service, const struct addrinfo *hints, struct addrinfo **result)`：把主机名/地址字符串、端口/服务名转换为套接字地址结构；取代过时的 `gethostbyname`/`getservbyname`。\
  优点：#hl[可重入]（线程安全）、可写#hl[协议无关]（IPv4/IPv6 通用）代码；缺点：有点复杂，但常见用法模板很有限。配套：`freeaddrinfo(result)` 释放整个链表；`gai_strerror(errcode)` 把错误码转成消息。\
  `getnameinfo` 是逆过程：把套接字地址转成主机名与服务名（`NI_NUMERICHOST` 要求返回数字地址而不是反向 DNS 名）。
]

#note("`addrinfo` 结构与返回链表")[
  ```c
  struct addrinfo {
      int              ai_flags;     /* hints 中的标志 */
      int              ai_family;    /* socket 第 1 个参数：AF_INET / AF_INET6 */
      int              ai_socktype;  /* socket 第 2 个参数：SOCK_STREAM ... */
      int              ai_protocol;  /* socket 第 3 个参数 */
      char            *ai_canonname; /* 规范主机名 */
      size_t           ai_addrlen;   /* ai_addr 结构大小 */
      struct sockaddr *ai_addr;      /* 指向套接字地址结构 */
      struct addrinfo *ai_next;      /* 链表下一项 */
  };
  ```
  `getaddrinfo` 返回一个#hl[链表]，每个节点都带有可直接传给 `socket` 的三个参数以及可直接传给 `connect/bind` 的地址结构。#hl[客户端]沿链表逐个尝试 `socket + connect` 直到成功；#hl[服务器]沿链表尝试 `socket + bind` 直到成功。常见 `hints`：`ai_family=AF_INET`（只用 IPv4）或 `AF_UNSPEC`（IPv4/IPv6 都可）；`ai_socktype=SOCK_STREAM`；`AI_NUMERICSERV`（service 是数字端口）；`AI_ADDRCONFIG`（按本机配置过滤）；服务器加 `AI_PASSIVE`（host 传 NULL，表示通配地址/任意网卡）。
]

#example("hostinfo.c：枚举域名对应的 IP 地址")[
  #strong[题目]：hostinfo.c：枚举域名对应的 IP 地址。请阅读下列材料，完成分析并回答其中问题。

  ```c
  memset(&hints, 0, sizeof(struct addrinfo));
  hints.ai_family = AF_INET;       /* IPv4 only */
  hints.ai_socktype = SOCK_STREAM; /* connections only */
  if ((rc = getaddrinfo(argv[1], NULL, &hints, &listp)) != 0) {
      fprintf(stderr, "getaddrinfo error: %s\n", gai_strerror(rc)); exit(1);
  }
  flags = NI_NUMERICHOST;
  for (p = listp; p; p = p->ai_next) {
      Getnameinfo(p->ai_addr, p->ai_addrlen, buf, MAXLINE, NULL, 0, flags);
      printf("%s\n", buf);
  }
  Freeaddrinfo(listp);
  ```
  运行 `./hostinfo localhost` -> `127.0.0.1`；`./hostinfo whaleshark.ics.cs.cmu.edu` -> `128.2.210.175`；`./hostinfo twitter.com` 输出多个 IP。
]

#example("`open_clientfd` 与 `open_listenfd`（csapp.c 辅助函数）")[
  #strong[题目]：#strong[`int open_clientfd(char *hostname, char *port)`]：
  ```c
  memset(&hints, 0, sizeof(struct addrinfo));
  hints.ai_socktype = SOCK_STREAM;
  hints.ai_flags = AI_NUMERICSERV | AI_ADDRCONFIG;
  Getaddrinfo(hostname, port, &hints, &listp);
  for (p = listp; p; p = p->ai_next) {
      if ((clientfd = socket(p->ai_family, p->ai_socktype, p->ai_protocol)) < 0)
          continue;                         /* 本节点 socket 失败，试下一个 */
      if (connect(clientfd, p->ai_addr, p->ai_addrlen) != -1)
          break;                            /* 连接成功 */
      Close(clientfd);                      /* 连接失败，试下一个 */
  }
  Freeaddrinfo(listp);
  if (!p) return -1; else return clientfd;
  ```
  #strong[`int open_listenfd(char *port)`]：
  ```c
  memset(&hints, 0, sizeof(struct addrinfo));
  hints.ai_socktype = SOCK_STREAM;           /* 接受连接 */
  hints.ai_flags = AI_PASSIVE | AI_ADDRCONFIG | AI_NUMERICSERV; /* 任意 IP + 数字端口 */
  Getaddrinfo(NULL, port, &hints, &listp);
  for (p = listp; p; p = p->ai_next) {
      if ((listenfd = socket(p->ai_family, p->ai_socktype, p->ai_protocol)) < 0)
          continue;
      optval = 1;
      Setsockopt(listenfd, SOL_SOCKET, SO_REUSEADDR, (const void *)&optval, sizeof(int)); /* 消除 Address already in use */
      if (bind(listenfd, p->ai_addr, p->ai_addrlen) == 0)
          break;
      Close(listenfd);
  }
  Freeaddrinfo(listp);
  if (!p) return -1;
  if (listen(listenfd, LISTENQ) < 0) { Close(listenfd); return -1; }
  return listenfd;
  ```
  关键：两个函数都#hl[协议无关]（不写死 AF_INET）；`SO_REUSEADDR` 让重启服务器时不被 TIME_WAIT 端口占用阻塞。
]

=== 回显（echo）客户端与服务器

#example("echo 客户端（echoclient.c）")[
  #strong[题目]：echo 客户端（echoclient.c）。请阅读下列材料，完成分析并回答其中问题。

  ```c
  int main(int argc, char **argv) {
      int clientfd; char *host = argv[1], *port = argv[2], buf[MAXLINE]; rio_t rio;
      clientfd = Open_clientfd(host, port);
      Rio_readinitb(&rio, clientfd);
      while (Fgets(buf, MAXLINE, stdin) != NULL) {
          Rio_writen(clientfd, buf, strlen(buf));   /* 发一行给服务器 */
          Rio_readlineb(&rio, buf, MAXLINE);        /* 读服务器回显 */
          Fputs(buf, stdout);                       /* 打印到屏幕 */
      }
      Close(clientfd);
      exit(0);
  }
  ```
  注意 `rio` 绑定到 `clientfd`；客户端从标准输入读一行，写到套接字，再用同一个缓冲 `buf` 读回显并打印。
]

#example("迭代式 echo 服务器（echoserveri.c + echo.c）")[
  #strong[题目]：迭代式 echo 服务器（echoserveri.c + echo.c）。请阅读下列材料，完成分析并回答其中问题。

  ```c
  void echo(int connfd) {
      size_t n; char buf[MAXLINE]; rio_t rio;
      Rio_readinitb(&rio, connfd);
      while ((n = Rio_readlineb(&rio, buf, MAXLINE)) != 0) {
          printf("server received %d bytes\n", (int)n);
          Rio_writen(connfd, buf, n);
      }
  }
  int main(int argc, char **argv) {
      int listenfd, connfd; socklen_t clientlen;
      struct sockaddr_storage clientaddr;
      char client_hostname[MAXLINE], client_port[MAXLINE];
      listenfd = Open_listenfd(argv[1]);
      while (1) {
          clientlen = sizeof(struct sockaddr_storage);   /* Important! 每次都要重置 */
          connfd = Accept(listenfd, (SA *)&clientaddr, &clientlen);
          Getnameinfo((SA *)&clientaddr, clientlen,
                      client_hostname, MAXLINE, client_port, MAXLINE, 0);
          printf("Connected to (%s, %s)\n", client_hostname, client_port);
          echo(connfd);
          Close(connfd);                                 /* 关闭本次连接 */
      }
      exit(0);
  }
  ```
  `echo` 循环读到 EOF（返回 0）为止；客户端 `close(clientfd)` 后服务器读到 EOF，`echo` 返回，主循环关闭 `connfd`。可以用 `telnet <host> <port>` 测试：telnet 连上后键入行，观察回显；`Ctrl-]` 然后 quit 退出。\
  #key[陷阱]：`clientlen` 每次调用 `accept` 前必须重置为 `sizeof(struct sockaddr_storage)`，否则 `accept` 可能把长度改小，下一次只写入部分地址；`connfd` 每轮必须关闭，否则 fd 泄漏；`struct sockaddr_storage` 足够大以容纳 IPv4/IPv6 任意地址。
]

#note("为什么迭代服务器会阻塞（引向第 12 章）")[
  迭代服务器一次只处理一个客户端：客户端 1 连上后若迟迟不发数据（用户出去吃午饭），服务器阻塞在 `echo` 的 `Rio_readlineb`，客户端 2 虽能完成 TCP 连接（内核 backlog 排队，`connect` 返回），但它的数据在服务器缓冲区里等待，服务器永远不会 `accept` 它；客户端 2 的 `rio_readlineb` 也阻塞。解决：并发服务器（`fork`/线程/事件驱动），见第 12 章。
]

== 11.4 Web 基础与 HTTP 协议

#defn("Web 与 HTTP")[
  Web 客户端（浏览器）与 Web 服务器通过 #hl[HTTP（HyperText Transfer Protocol）] 通信：客户端与服务器建立 TCP 连接 $->$ 客户端请求内容 $->$ 服务器响应内容 $->$ 最终关闭连接。HTTP/1.1 规范见 RFC 2616（1999）。分层：IP 传数据报 $->$ TCP 提供字节流 $->$ HTTP 传输 Web 内容。\
  #strong[内容（content）]：一段字节序列，附带 #hl[MIME 类型]：`text/html`（HTML 文档）、`text/plain`（纯文本）、`image/gif`、`image/png`、`image/jpeg` 等。\
  #strong[静态内容]：存在文件中、按请求原样返回（HTML、图片、音频）；#strong[动态内容]：服务器按请求#hl[现场生成]（执行一个程序，如 CGI 脚本）。Web 内容总是与服务器管理的某个文件关联（静态是文件本身，动态是可执行程序）。
]

#note("URL（Uniform Resource Locator）")[
  例：`http://www.cmu.edu:80/index.html`。\
  客户端用前缀 `http://www.cmu.edu:80` 推断：协议（HTTP）、服务器主机（www.cmu.edu）、监听端口（80）。\
  服务器用后缀 `/index.html`：判断静态还是动态（没有硬性规则；一种约定是 `cgi-bin` 目录放可执行程序；Tiny 用 URI 是否含 `cgi-bin` 判断）；在文件系统中找文件；后缀开头的 `/` 表示内容根目录，最小后缀 `/` 被扩展为配置的默认文件名（通常 `index.html`）。
]

#defn("HTTP 请求与响应格式")[
  #strong[HTTP 请求] = 请求行 + 0 或多个请求报头 + 空行：
  ```text
  <method> <uri> <version>\r\n
  <header name>: <header data>\r\n
  ...
  \r\n
  ```
  `<method>` 是 GET、POST、OPTIONS、HEAD、PUT、DELETE、TRACE 之一；`<uri>` 对代理是完整 URL，对服务器通常是 URL 后缀（路径+查询串）；`<version>` 为 `HTTP/1.0` 或 `HTTP/1.1`。报头提供附加信息（`Host`、`User-Agent`、`Accept`、`Cookie`……）。

  #strong[HTTP 响应] = 响应行 + 0 或多个响应报头 + 空行 + 可选内容（响应体）：
  ```text
  <version> <status code> <status msg>\r\n
  <header name>: <header data>\r\n
  ...
  \r\n
  <content>
  ```
  状态码：`200 OK`（请求成功处理）、`301 Moved`（资源移动到新 URL，Location 头给出）、`404 Not found`（服务器找不到文件）；常见还有 `403 Forbidden`、`501 Not Implemented`、`500`。响应报头：`Content-Type`（响应体 MIME 类型）、`Content-Length`（响应体长度）、`Last-Modified`、`Date`、`Server` 等。#key[每行以 `\r\n` 结尾，空行 `\r\n` 作为报头结束标志]。
]

#example("一次 HTTP 事务（telnet www.cmu.edu 80）")[
  #strong[题目]：一次 HTTP 事务（telnet www.cmu.edu 80）。请阅读下列材料，完成分析并回答其中问题。

  ```http
  GET / HTTP/1.1
  Host: www.cmu.edu

  HTTP/1.1 301 Moved Permanently
  Date: Wed, 05 Nov 2014 17:05:11 GMT
  Server: Apache/1.42 (Unix)
  Location: http://www.cmu.edu/index.shtml
  Transfer-Encoding: chunked
  Content-Type: text/html; charset=...

  ...
  Connection closed by foreign host.
  ```
  第二次请求 `GET /index.shtml HTTP/1.1` + `Host: www.cmu.edu` 得到 `HTTP/1.1 200 OK` 与 HTML 内容。可以看到：请求必须带 `Host`（HTTP/1.1）；响应可能是 301 重定向或 200；报头与正文之间有空行；服务器完成响应后关闭连接（HTTP/1.0 风格）。浏览器实际发出的请求还有 `User-Agent`、`Accept`、`Accept-Language`、`Accept-Encoding`、`Connection: keep-alive` 等；响应有 `Content-Length`、`Content-Type`、`Keep-Alive`、`Date`、`Server`。
]

#note("HTTP/1.0 vs HTTP/1.1 与 chunked 编码")[
  #table(
    columns: (1.0fr, 2.2fr),
    align: (left, left),
    fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
    table.header([特性], [说明]),
    [连接], [HTTP/1.0 每个事务新建连接；HTTP/1.1 支持#hl[持久连接]（persistent connections，`Connection: keep-alive`），同一连接上完成多个事务],
    [Host 头], [HTTP/1.1 #key[要求] `Host: www.cmu.edu`，使一台主机可托管多个网站（虚拟主机）],
    [分块传输], [HTTP/1.1 支持 `Transfer-Encoding: chunked`：把正文分成块，每块前缀是#hl[十六进制字节数]，最后以 `0` 块结束；标准方式是用 `Content-Length` 给出总长（需要缓冲整个消息）],
    [缓存], [HTTP/1.1 增加缓存相关支持],
  )
  Chunked 例子：`d75\r\n` 表示下一个块长 `0xd75 = 3445` 字节，随后是 HTML 内容，再 `\r\n`，然后 `0\r\n\r\n` 表示结束（第二块 0 字节）。优点：服务器无需缓冲整个响应即可边生成边发，适合动态内容。
]

#example("代理（Proxy）")[
  #strong[题目]：代理是客户端与源服务器之间的中间人：对客户端而言像服务器，对服务器而言像客户端。流程：客户端请求 $->$ 代理请求 $->$ 源服务器响应 $->$ 代理响应客户端。用途：#hl[缓存]（多个客户端共享缓存内容，从快而便宜的本地网络取）、日志、匿名化、过滤、转码等。代理缓存示例：Client B 请求 `foo.html`，代理缓存命中直接返回，不打扰源服务器。
]

== 11.5 Tiny Web 服务器

#defn("Tiny 的结构与局限")[
  Tiny 是教材中的#hl[顺序（迭代）] Web 服务器：接受连接 $->$ 从连接读请求 $->$ 拆成 `<method> <uri> <version>` $->$ 非 GET 返回错误 $->$ URI 含 `cgi-bin` 则服务动态内容（`fork` 子进程执行程序），否则服务静态内容（复制文件到输出）。支持静态与动态内容（文本、HTML、GIF、PNG、JPEG），约 239 行带注释 C 代码；不是完整健壮的服务器：可能被畸形 HTTP 请求破坏（如行尾只用 `\n` 而非 `\r\n`）。
]

#example("Tiny 服务静态内容 `serve_static`")[
  #strong[题目]：Tiny 服务静态内容 `serve_static`。请阅读下列材料，完成分析并回答其中问题。

  ```c
  void serve_static(int fd, char *filename, int filesize) {
      int srcfd; char *srcp, filetype[MAXLINE], buf[MAXBUF];
      get_filetype(filename, filetype);
      sprintf(buf, "HTTP/1.0 200 OK\r\n");
      sprintf(buf, "%sServer: Tiny Web Server\r\n", buf);
      sprintf(buf, "%sConnection: close\r\n", buf);
      sprintf(buf, "%sContent-length: %d\r\n", buf, filesize);
      sprintf(buf, "%sContent-type: %s\r\n\r\n", buf, filetype);
      Rio_writen(fd, buf, strlen(buf));         /* 发响应报头 */
      srcfd = Open(filename, O_RDONLY, 0);
      srcp = Mmap(0, filesize, PROT_READ, MAP_PRIVATE, srcfd, 0);  /* 文件映射进内存 */
      Close(srcfd);
      Rio_writen(fd, srcp, filesize);           /* 发正文（直接从映射区写） */
      Munmap(srcp, filesize);
  }
  ```
  静态服务流程：`get_filetype` 按扩展名决定 MIME；先发一行行拼接的响应头（`Connection: close` 表示响应完关连接）；用 `mmap` 把文件映射到虚拟内存，`Rio_writen` 把映射区内容写到套接字（无需用户态复制），最后 `munmap`。作业 11.9 要求改用 `Malloc(filesize) + Rio_readn(srcfd, srcp, filesize) + Rio_writen(fd, srcp, filesize) + Free(srcp)`，对比：`mmap` 零拷贝、适合大文件；`malloc+readn+writen` 通用、可移植。
]

#example("Tiny 服务动态内容（CGI）")[
  #strong[题目]：若 URI 含 `/cgi-bin`（如 `GET /cgi-bin/env.pl HTTP/1.1`），Tiny 假定是动态内容：`fork` 子进程，在该进程 `execve` 执行 URI 指定的程序；子进程运行生成内容写到 stdout；服务器（父进程）捕获子进程输出并原样转发给客户端。CGI（Common Gateway Interface）规范回答四个问题：
  + 客户端如何把参数传给服务器？$->$ 参数附在 URI 的 `?` 之后，用 `&` 分隔，空格编码为 `+` 或 `%20`。例 `http://add.com/cgi-bin/adder?15213&18213`。
  + 服务器如何把参数传给子进程？$->$ 通过环境变量 `QUERY_STRING`（`?` 之后的整个字符串，如 `"15213&18213"`）；子进程用 `getenv("QUERY_STRING")` 取出。
  + 服务器如何传递其他信息？$->$ 其他 CGI 环境变量（`SERVER_NAME`、`REQUEST_METHOD` 等，Tiny 简化只设 `QUERY_STRING`）。
  + 服务器如何捕获子进程输出？$->$ 子进程把内容写 stdout；服务器在子进程里 `Dup2(fd, STDOUT_FILENO)` 把 stdout 重定向到连接套接字 fd，`execve` 后程序输出直接进入客户端连接。
]

#example("`serve_dynamic` 与 `adder.c`")[
  #strong[题目]：`serve_dynamic` 与 `adder.c`。请阅读下列材料，完成分析并回答其中问题。

  ```c
  void serve_dynamic(int fd, char *filename, char *cgiargs) {
      char buf[MAXLINE], *emptylist[] = { NULL };
      sprintf(buf, "HTTP/1.0 200 OK\r\n");
      Rio_writen(fd, buf, strlen(buf));
      sprintf(buf, "Server: Tiny Web Server\r\n");
      Rio_writen(fd, buf, strlen(buf));
      if (Fork() == 0) {                       /* 子进程 */
          setenv("QUERY_STRING", cgiargs, 1);  /* 设置环境变量 */
          Dup2(fd, STDOUT_FILENO);             /* stdout 重定向到客户端连接 */
          Execve(filename, emptylist, environ);/* 运行 CGI 程序 */
      }
      Wait(NULL);                              /* 父进程等待并回收子进程 */
  }
  ```
  注意：只有#hl[子进程]知道动态内容的 `Content-type` 与 `Content-length`，所以由 CGI 程序自己输出（`printf("Content-length: %d\r\n", strlen(content)); printf("Content-type: text/html\r\n\r\n"); printf("%s", content); fflush(stdout);`）；父进程只发 `200 OK` 与 `Server` 头。
  `adder.c` 解析：`buf = getenv("QUERY_STRING"); p = strchr(buf, '&'); *p = '\0'; strcpy(arg1, buf); strcpy(arg2, p+1); n1 = atoi(arg1); n2 = atoi(arg2);`，再拼 HTML 内容输出。telnet 测试 `GET /cgi-bin/adder?15213&18213 HTTP/1.0` 得到 `The answer is: 15213 + 18213 = 33426`。
]

#warn("Tiny 与 CGI 的易错点")[
  + Tiny 用 HTTP/1.0 风格（每个响应 `Connection: close`，处理完关闭连接）；请求行拆参时 `sscanf(buf, "%s %s %s", method, uri, version)`；URI 与查询串要分开：`parse_uri` 找到 `?` 后把查询串复制出来并把 `?` 改成 `\0` 截断文件名。
  + 动态响应的#key[报头格式]：CGI 子进程必须输出 `Content-length` 与 `Content-type` 以及空行，再接正文；否则浏览器解析失败。父进程在 `fork` 前已经发了 `HTTP/1.0 200 OK` 与 `Server` 头。
  + Tiny 的 `serve_dynamic` 里 `Wait(NULL)` 让父进程同步等待 CGI 完成——顺序服务器因此被阻塞（作业 11.8 改为 `SIGCHLD` 异步回收）。
  + `fork` 后子进程继承 `fd` 和 `listenfd`：子进程不需要 `listenfd`（CGI 子进程通常也继承），父进程必须 `close` 不需要的副本，否则引用计数不归零，连接/监听端口无法释放。
]

== 11.6 实验：并发 HTTP 静态文件服务器（httpserver）

#method("httpserver 的设计要点（实验十一）")[
  + #strong[主进程循环]：`open_listenfd(port)` 监听；循环 `accept`；每来一个连接 `fork`：子进程先 `close(listenfd)`，再解析请求、发响应，最后 `exit(0)`；父进程立刻 `close(connfd)` 回到 `accept`。
  + #strong[请求解析 `doit`]：`rio_readlineb` 读请求行，`sscanf` 拆 `method uri version`；方法不是 `GET` 返回 `501 Not Implemented`（`strcasecmp(method,"GET")!=0`）；逐行读请求头直到空行；URI 解析：`?` 后查询串截掉、`/` 或结尾 `/` 补 `index.html`、路径含 `..` 返回 `403 Forbidden`（防止目录穿越）；`stat(filename,&sbuf)<0` 返回 `404 Not found`；非普通文件或不可读（`!S_ISREG || access(filename,R_OK)!=0`）返回 `403`。
  + #strong[静态响应 `serve_static`]：用 `stat` 拿 `st_size` 与 `st_mtime`；`Content-Length: st_size`；`Content-Type` 按扩展名查表（`.html` $->$ `text/html`、`.txt` $->$ `text/plain` 等）；`Last-Modified` 用 `gmtime_r` 格式化为 GMT；正文#hl[分块]（8KB 缓冲）循环 `read/write`（或 `rio_readn/rio_writen`），大文件不一次读入内存。
  + #strong[资源回收]：`main` 里 `sigaction` 注册 `SIGCHLD` 处理函数：`while (waitpid(-1, NULL, WNOHANG) > 0);`，入口保存 `errno`、出口恢复，`sa_flags = SA_RESTART`（被信号打断的 `accept` 自动重启）；在 main 开头 `signal(SIGPIPE, SIG_IGN)`，客户端中途断开导致子进程写已关闭套接字时只返回 `EPIPE`，不会杀死写进程。
  + #strong[错误响应 `clienterror`]：对 400/403/404/501 构造 HTML 错误页，含状态行、Content-Type/Content-Length 和原因说明（如 404 “服务器上不存在该文件”、403 “路径超出了文档根目录”、501 “只实现了 GET 方法”、400 “请求行格式不正确”）。
]

#example("实验测试结果与调试经历（报告摘要）")[
  #strong[题目]：实验测试结果与调试经历（报告摘要）。请阅读下列材料，完成分析并回答其中问题。

  + 编译：`gcc -Wall -Wextra -O2 -g` 无警告，生成 `httpserver`；启动 `./httpserver -p 8080 -d www`。
  + telnet `GET /index.html HTTP/1.0` 返回 `HTTP/1.0 200 OK`、`Content-length: 735`、`Content-type: text/html`、`Last-Modified` 真实时间、HTML 正文。
  + 异常请求：`/missing.html` $->$ 404；POST $->$ 501；`/../etc/passwd` $->$ 403。
  + 并发验证：一个 curl 以 400KB/s 慢速下载 1MB `data.bin` 期间，0.4s 后另一个请求首页在 `0.001291s` 内返回 200（若串行需等大文件传完）；8 个 curl 同时下载同一 1MB 文件，8 份 MD5 全部与源文件一致。
  + 稳定性：连续 200 个请求前后读 `/proc/<pid>/fd` 均只有 4 个描述符（stdin/stdout/stderr/listenfd）；`ps --ppid` 无残留子进程，僵尸数为 0。
  + 踩过的坑：① 父进程忘了关 `connfd` $->$ 每请求多一个 fd，几十次后 `/proc/<pid>/fd` 持续上涨，补上 `close(connfd)` 后稳定为 4；② 子进程忘了关 `listenfd` $->$ 重启服务器时端口被占用（`lsof` 看到旧子进程握着监听套接字）；③ Ctrl-C 中断 curl 下载使服务器退出 $->$ 子进程写触发 `SIGPIPE`，忽略后正常；④ telnet 通过管道喂请求时收到 EOF 立即退出看不到响应，需 `sleep 1` 等数据发完；⑤ `snprintf` 拼路径可能截断，改为先算长度再拼接。
]

== 11.7 典型例题与易错点

#example("例题 1：补全 echo 服务器循环（必考）")[
  #strong[题目]：常见填空：`clientlen = sizeof(struct sockaddr_storage);`（每次循环重置）；`connfd = Accept(listenfd, (SA *)&clientaddr, &clientlen);`；`echo(connfd);`；`Close(connfd);`。若是并发服务器（process-based）：`if (Fork() == 0) { Close(listenfd); echo(connfd); Close(connfd); exit(0); }`，父进程循环末尾执行 `Close(connfd);`（#key[父进程必须关闭 connfd，否则引用计数永不归零、连接不会真正关闭、fd 泄漏]）。
]

#example("例题 2：`fork` 并发服务器的 fd 引用计数")[
  #strong[题目]：`accept` 后 `connfd`（比如 4）的打开文件项 `refcnt=1`；`fork` 后父子描述符表都含 fd 4，`refcnt=2`，同时监听描述符 `listenfd`（3）也被继承（`refcnt=2`）。父进程 `Close(connfd)` $->$ `refcnt=1`（子进程仍持有，连接保持）；子进程 `Close(listenfd)` $->$ 监听项 `refcnt=1`（父进程仍监听）。子进程处理完 `Close(connfd)` $->$ `refcnt=0`，TCP 发送 FIN，连接真正关闭；子进程 `exit` 后其剩余 fd 全部关闭。若父进程不关 `connfd`：客户端关闭后连接项仍被父进程引用，服务器无法察觉连接结束，fd 和连接资源持续泄漏；若子进程不关 `listenfd`：服务器退出后旧子进程还握着监听端口，导致重启时 `Address already in use`。
]

#example("例题 3：HTTP 报文判断与修复")[
  #strong[题目]：题：某客户端发来 `GET /index.html HTTP/1.0\n\n`（用 LF 而非 CRLF）。Tiny 用 `Rio_readlineb` 按 `\n` 读行，读到 `GET /index.html HTTP/1.0\n`，下一行是 `\n`（空行），`strcmp(buf,"\r\n")` 不为 0，于是继续读请求头，可能阻塞或误读；因此 Tiny 会出错（文档明确提醒）。修复：按 `\r\n` 严格解析，或兼容 `\n`（同时用 `strcmp(buf,"\n")` 判断空行），并对空请求/超长请求做限长检查。\
  题：解释 `GET /cgi-bin/adder?15213&18213 HTTP/1.0` 的 `QUERY_STRING`、`argv`、输出。`QUERY_STRING="15213&18213"`；子进程 `argv={NULL}`（Tiny 用 `emptylist`），`execve` 执行 `./cgi-bin/adder`；adder 输出 `Content-length`/`Content-type` 头和 HTML 正文。
]

#example("例题 4：`getaddrinfo` 与协议无关")[
  #strong[题目]：问：为什么 `open_clientfd(host,port)` 要遍历 `addrinfo` 链表？因为同一主机名可能解析出多条地址（多个 IP、IPv4/IPv6），需要逐个尝试 `socket` + `connect`；`ai_family/ai_socktype/ai_protocol` 直接来自节点，代码无需写死 `AF_INET`。服务器同理遍历直到 `socket` + `bind` 成功，并用 `SO_REUSEADDR` 避免重启时地址占用。`ai_flags` 里 `AI_PASSIVE` 表示服务器通配地址（`host=NULL`），客户端用 `AI_ADDRCONFIG`；`AI_NUMERICSERV` 禁止把端口当服务名查 `/etc/services`。
]

#warn("第 11 章高频易错点")[
  + IP 地址/端口在网络字节序（#key[大端]）；点分十进制 `0x8002C2F2 = 128.2.194.242`；`localhost = 127.0.0.1`（回环地址）；DNS 是“域名 $->$ IP”分布式数据库，一个域名可对应多个 IP，一个 IP 可对应多个域名。
  + 连接由#key[套接字对]唯一标识（客户端临时端口 + 服务器熟知端口），不是只由端口；服务器用 80 区分 Web、7 区分 echo 靠的是同一 IP 上不同端口。
  + 服务器调用顺序是 `socket -> bind -> listen -> accept`，客户端是 `socket -> connect`；`listen` 把主动套接字变为监听套接字；`accept` 返回新的已连接描述符，原 `listenfd` 继续监听。
  + `accept` 每次调用前#key[重置 `clientlen`]；`fork` 并发服务器中#key[父关 connfd、子关 listenfd]；`connfd` 每轮 `Close`；`SIGCHLD` 处理函数必须循环 `waitpid(-1,NULL,WNOHANG)` 并保护 `errno`。
  + HTTP 请求/响应每行以 `\r\n` 结尾，报头结束是空行 `\r\n`；请求行 `<method> <uri> <version>`，响应行 `<version> <code> <msg>`；200 成功、301 移动、404 找不到、403 禁止、501 未实现；HTTP/1.1 必须带 `Host`，支持持久连接与 chunked。
  + Tiny 里动态内容需要 `fork` + `execve`，参数通过 `QUERY_STRING` 环境变量传递，子进程 `dup2(fd, STDOUT_FILENO)` 把输出重定向到客户端连接；`Content-length/Content-type` 由 CGI 子进程输出；父进程 `Wait(NULL)` 会阻塞（可改 `SIGCHLD`）。
  + `serve_static` 里 `mmap` 映射文件后 `Close(srcfd)` 没问题（映射仍有效），最后要 `Munmap`；用 `malloc+rio_readn` 版本要 `Free`，避免泄漏。
  + 浏览器请求的 `uri` 只是后缀（如 `/index.html`），不是完整 URL；代理收到的是完整 URL。``? 后的参数不属于文件名，解析时要截断。
  + 慢速客户端会阻塞迭代服务器（TCP backlog 只能缓冲连接，不能替你服务）；用 `fork`/线程/事件驱动解决。
]

#extend("网络与 Web 的真实世界")[
  + #strong[HTTP/1.1 之后]：HTTP/2 多路复用、头部压缩、服务器推送；HTTP/3 基于 QUIC/UDP，0-RTT；TLS 在 TCP 之上加密（HTTPS = HTTP over TLS），对应第 10 章的 fd 字节流抽象不变，只是套接字换成了 SSL 对象。
  + #strong[高性能服务器架构]：第 12 章将比较进程并发（Apache prefork）、线程并发（Apache worker、线程池）、事件驱动（nginx、Node.js）与混合（prethreaded）；C10K/C10M 问题催生 `epoll`/`kqueue`/`io_uring`。
  + #strong[CDN 与代理]：正向代理/反向代理、缓存层级、负载均衡（DNS 轮询、LVS、anycast）；与 `Host` 头、`Via`、`X-Forwarded-For` 等报头相关。
  + #strong[安全]：目录穿越（`..` 检查，实验 httpserver 403）、请求走私、CRLF 注入、缓冲区溢出（第 9 章）、慢速攻击（Slowloris）——服务器必须设超时与限长；`SIGPIPE`、资源泄漏、僵尸进程是运维常见故障。
]



== 易混对比与条件失效（速查卡）

#table(
  columns: (1.05fr, 1.75fr, 1.7fr),
  align: (left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([易混点], [正确区分], [条件失效会怎样]),
  [监听 vs 已连接描述符], [监听描述符生命周期同服务器；`accept` 返回的新 `connfd` 对应单个连接], [服务完不关 `connfd` $->$ fd 泄漏；关闭 `listenfd` $->$ 无法接新连接],
  [fork 后父子关 fd], [子关 `listenfd`、父关 `connfd`；引用计数归零连接才关闭], [父不关 `connfd` 连接不释放；子不关 `listenfd` 端口重启被占],
  [HTTP/1.0 vs 1.1], [1.0 每事务新连接；1.1 持久连接、必须 Host、chunked], [对 1.1 请求漏 `Host`；把 `\r\n` 写成 `\n` 使 Tiny 解析失败],
  [Tiny 静态 vs 动态], [静态 `mmap` 文件写套接字；动态 `fork+execve`，`QUERY_STRING` 传参，`dup2` 重定向 stdout], [以为父进程输出 Content-length/Content-type $->$ 动态响应错乱],
  [慢客户端与 backlog], [backlog 只缓冲连接请求，不替你服务], [以为 connect 返回就已服务；迭代服务器被一个慢请求卡死],
  [SIGPIPE 与 SIGCHLD], [SIGPIPE 默认终止写已关闭套接字的进程；SIGCHLD 需循环非阻塞回收], [不忽略 SIGPIPE $->$ 客户端中断杀死服务器；不回收 $->$ 僵尸],
)

#chsend(
  [网络分层：LAN/网桥/路由器/internet；协议=命名+交付；IP 32 位大端、DNS、端口 16 位、socket pair 唯一标识连接；socket API：服务器 getaddrinfo→socket→bind→listen→accept，客户端 getaddrinfo→socket→connect；监听 vs 已连接描述符；getaddrinfo 返回链表、hints/AI_PASSIVE/SO_REUSEADDR；HTTP 请求行/响应行+报头+`\r\n` 空行；状态码 200/301/403/404/501；1.1 Keep-Alive/Host/chunked；Tiny 静态 mmap、动态 fork+QUERY_STRING+dup2；httpserver：父子关 fd、SIGCHLD+SA_RESTART、SIGPIPE 忽略、8KB 分块。],
  [socket 流程 11.1–11.2｜HTTP/Tiny 11.3｜并发服务器 11.4｜完整题见《作业精讲》第 11 章],
  [① 服务器调用顺序？② 监听和已连接描述符区别？③ fork 并发服务器父子各关什么 fd，为什么？④ HTTP 请求行/响应行格式与 200/301/404/501 含义？⑤ Tiny 动态内容如何传参、谁输出 Content-type？],
  [① getaddrinfo→socket→bind→listen→accept ② 监听=连接请求端点生命周期同服务器；已连接=每次 accept 新建服务单个客户端 ③ 子关 listenfd、父关 connfd；引用计数归零连接才真正关闭，且避免端口占用/fd 泄漏 ④ `<method> <uri> <version>`/`<version> <code> <msg>`；成功/重定向/找不到/未实现 ⑤ URI `?` 后参数经 `QUERY_STRING` 环境变量；CGI 子进程输出 Content-type/Content-length],
)
