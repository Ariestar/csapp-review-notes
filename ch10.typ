#import "template.typ": *

= 第 10 章 系统级 I/O <ch10>

#chhead(
  [进程怎样读写文件和设备？`fork/dup2` 后哪些描述符共享偏移？为什么需要 RIO 与 stdio 缓冲？],
  [Unix 哲学 #hl[一切皆文件]：`open/read/write/close/lseek`（底层）$->$ #hl[RIO]（短读/缓冲，网络）$->$ #hl[stdio]（流/格式化）；核心模型：`fd 表 -> 打开文件表 -> v-node 表`],
  [fd 0/1/2、`open` 返回最小可用 fd、短读短写不是错误、RIO 四函数区别、三张表、`dup2`、stdio 刷缓冲时机、`stat/S_ISREG`],
  [`fd1/fd2/fd3` 与 `dup/dup2/fork` 的读写值、fd 编号、ffiles 类程序输出、`fstatcheck 3 < foo` 的 EBADF],
  [解释“共享打开文件项 = 共享偏移”、stdio 缓冲区被 fork 复制的现象、为什么 `printf` 不能用于信号处理与套接字],
  [标准 I/O 与系统调用关系、`strace`、二进制文件禁忌、kilo 源码（termios 原始模式/abuf 缓冲）],
  [第 8 章 fork 共享打开文件、第 11 章 RIO 套接字；C 文件指针 `FILE *`]
)

#thm("一句话结论")[
  Linux 文件＝#hl[字节序列]；设备、终端、套接字都映射为文件。`open` 返回#hl[最小可用] fd（进程启动占用 0/1/2）；`read/write` 返回实际读写字节数，#key[短读/短写不是错误]，$-1$ 才是错误（`EINTR` 要重试）。#hl[RIO]：`rio_readn/rio_writen` 无缓冲循环处理短读；`rio_readlineb/rio_readnb` 带 `rio_t` 缓冲；#key[不要把 `rio_readn` 与缓冲函数在同一 fd 上混用]。
]




== 10.1 Unix I/O 与文件

#defn("Linux 文件与 Unix I/O")[
  Linux 文件是一个由 $m$ 个字节组成的序列 $B_0, B_1, dots, B_(m-1)$。所有 I/O 设备都表示成文件：`/dev/sda2`（磁盘分区）、`/dev/tty2`（终端）；内核自身也表示为文件：`/boot/vmlinuz-...`（内核镜像）、`/proc`（内核数据结构）。这种“文件到设备的优雅映射”让内核导出统一接口 #hl[Unix I/O]：
  + #strong[打开/关闭文件]：`open()`、`close()`；
  + #strong[读/写文件]：`read()`、`write()`；
  + #strong[改变当前文件位置（seek）]：`lseek()`，指示下一次读写的位置 $k$。
]

#table(
  columns: (0.9fr, 2.0fr, 1.9fr),
  align: (left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([文件类型], [含义], [说明]),
  [普通文件 Regular file], [包含任意数据], [分为文本文件（仅 ASCII/Unicode 字符）与二进制文件（其余：目标文件、图片等）；#key[内核不区分两者]],
  [目录 Directory], [一组相关文件的索引], [由“链接（link）”数组组成，每个链接把文件名映射到文件；至少含 `.`（自身）与 `..`（父目录）],
  [套接字 Socket], [与另一台机器上进程通信的端点], [第 11 章网络编程的基础],
  [其他], [命名管道 FIFO、符号链接、字符/块设备], [超出本章范围],
)

#note("文本文件、换行符与目录层次")[
  #strong[文本行]：以换行符 `'\n'` 结尾的字符序列；`'\n'` 的字节值 0x0a 即 ASCII 的 LF（line feed）。#strong[EOL 差异]：Linux/macOS 用 `\n`（0x0a，LF）；Windows 与 Internet 协议用 `\r\n`（0x0d 0x0a，CR+LF）。\
  #strong[目录层次]：以根目录 `/` 为锚点的树；内核为每个进程维护#hl[当前工作目录 cwd]（`cd` 修改）。#strong[路径名]：绝对路径以 `/` 开头（如 `/home/droh/hello.c`）；相对路径从 cwd 出发（如 `../home/droh/hello.c`，假设 cwd 是 `/home/bryant`）。目录操作命令：`mkdir`、`ls`、`rmdir`。
]

== 10.2 打开、关闭、读写文件

#method("四个系统调用与必须检查的错误")[
  + `int open(const char *filename, int flags, mode_t mode)`：通知内核准备访问文件，返回一个小的#hl[文件描述符 fd]；出错返回 $-1$。flags 组合：`O_RDONLY`、`O_WRONLY`、`O_RDWR`、`O_CREAT`、`O_TRUNC`、`O_APPEND`；`mode` 指定新文件权限（如 `S_IRUSR|S_IWUSR` = 0600）。Linux shell 创建的每个进程一开始就有三个打开的 fd：`0` 标准输入 stdin、`1` 标准输出 stdout、`2` 标准错误 stderr（通常关联终端）。
  + `int close(int fd)`：通知内核结束访问；出错返回 $-1$。在多线程程序中，关闭一个已经关闭的 fd 是灾难（fd 号可能已被别的线程复用）——检查返回值，即使是 `close`。
  + `ssize_t read(int fd, void *buf, size_t n)`：从当前文件位置复制最多 $n$ 字节到内存 `buf`，更新文件位置；返回实际读到的字节数（`ssize_t` 有符号）；返回 $-1$ 表示错误；返回 0 表示 EOF。#key[短读（short count）：$0 < "nbytes" < n$ 不是错误]。
  + `ssize_t write(int fd, const void *buf, size_t n)`：从内存写最多 $n$ 字节到当前文件位置，更新位置；返回实际写入字节数；$-1$ 错误；同样可能#hl[短写]（不是错误）。
]

#warn("短读/短写何时发生")[
  #table(
    columns: (1.7fr, 1.7fr),
    align: (left, left),
    fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
    table.header([可能发生短读/短写的情况], [不会发生的情况]),
    [读时遇到 EOF；从终端读文本行；读/写网络套接字], [从磁盘文件读取（除 EOF）；向磁盘文件写入],
  )
  最佳实践：#hl[永远允许短读/短写]——循环直到传输完 $n$ 字节（或 EOF/错误）。网络编程中这几乎是常态（TCP 字节流可能分多次到达）。
]

#example("最简单的回显：一次一个字节（cpstdin）")[
  #strong[题目]：下列 `cpstdin.c` 用 `Read(STDIN_FILENO, &c, 1)` 与 `Write(STDOUT_FILENO, &c, 1)` 循环把标准输入复制到标准输出。说明程序功能；若从终端输入一行文本，`strace -e trace=read,write ./cpstdio` 大约会看到多少次系统调用？为什么一次 `read/write` 实际传输的字节数可能少于请求的 $n$？RIO 与 stdio 缓冲分别要解决什么问题？

  ```c
  #include "csapp.h"
  int main(void) {
      char c;
      while (Read(STDIN_FILENO, &c, 1) != 0)
          Write(STDOUT_FILENO, &c, 1);
      exit(0);
  }
  ```
  每次只读写 1 字节，但每字节要陷入内核一次（系统调用开销 $>$ 10000 时钟周期），实际很慢；即便改用大缓冲区，#strong[一次 `read`/`write` 也可能只传部分数据]（短读/短写）。这就是 RIO 和 stdio 存在的理由。`strace -e trace=read,write ./cpstdio` 可看到大量逐字节的系统调用。
]

== 10.3 RIO：健壮的 I/O 包

#defn("RIO（Robust I/O）包")[
  RIO 是 CS:APP 提供的包装函数集，自动处理短读/短写，特别适合网络程序。提供两类函数：
  + #strong[无缓冲输入/输出]（二进制数据）：`rio_readn(int fd, void *usrbuf, size_t n)`、`rio_writen(int fd, void *usrbuf, size_t n)`；接口类似 `read/write`，`rio_readn` #hl[只在遇到 EOF 时返回短计数]，`rio_writen` #hl[永不返回短计数]；适用于“你知道要读多少字节”的场景；两个函数可在同一描述符上任意交错调用。
  + #strong[带缓冲输入]（文本行与二进制）：`void rio_readinitb(rio_t *rp, int fd)`、`ssize_t rio_readlineb(rio_t *rp, void *usrbuf, size_t maxlen)`、`ssize_t rio_readnb(rio_t *rp, void *usrbuf, size_t n)`；返回读到的字节数，EOF 返回 0，错误 $-1$。`rio_readlineb` 读一行文本直到 `maxlen`、EOF 或 `\n`（包含换行符并补 `\0`）；`rio_readnb` 读最多 `n` 字节直到 `n`、EOF。`rio_readlineb` 与 `rio_readnb` 可任意交错；#key[不要与无缓冲的 `rio_readn` 在同一描述符上混用]（缓冲会“多吃”数据）。
]

#example("`rio_readn` 的实现（处理短读和 EINTR）")[
  #strong[题目]：下列代码实现 `ssize_t rio_readn(int fd, void *usrbuf, size_t n)`。请逐分支说明：`read` 返回负值且 `errno == EINTR`、返回负值且其他 `errno`、返回 0、返回正数时分别如何处理；为什么返回负数且 `EINTR` 时置 `nread = 0` 继续循环；函数最终返回值是什么；它何时才可能返回小于 $n$ 的短计数？

  ```c
  ssize_t rio_readn(int fd, void *usrbuf, size_t n) {
      size_t nleft = n;
      ssize_t nread;
      char *bufp = usrbuf;
      while (nleft > 0) {
          if ((nread = read(fd, bufp, nleft)) < 0) {
              if (errno == EINTR)  /* 被信号处理函数中断 */
                  nread = 0;       /* 重新调用 read */
              else
                  return -1;       /* 真正的错误，errno 由 read 设置 */
          } else if (nread == 0)
              break;               /* EOF */
          nleft -= nread;
          bufp += nread;
      }
      return (n - nleft);          /* 返回实际读取字节数 */
  }
  ```
  `rio_writen` 类似：循环 `write` 直到写完 $n$ 字节；`write` 返回 0 或负数都视为错误（除非 `EINTR` 重试）。注意 `nread < 0` 时 `errno == EINTR` 要#hl[重试]，这是信号与 I/O 交互的经典细节。
]

#defn("缓冲 RIO 的数据结构（`rio_t`）")[
  文件关联一个内部缓冲区，保存“已从文件读入但还没被用户代码读走”的字节：
  ```c
  #define RIO_BUFSIZE 8192
  typedef struct {
      int    rio_fd;                 /* 关联的描述符 */
      int    rio_cnt;                /* 缓冲区中未读字节数 */
      char  *rio_bufptr;             /* 下一个未读字节位置 */
      char   rio_buf[RIO_BUFSIZE];   /* 内部缓冲区 */
  } rio_t;
  ```
  层次：已读走 | 缓冲区中未读（`rio_bufptr` 到末尾，`rio_cnt` 个）| 文件中未读（从当前文件位置起）。
  `rio_readinitb` 设置 `rio_fd=fd`、`rio_cnt=0`、`rio_bufptr=rio_buf`。内部 `rio_read(rp, usrbuf, n)`：若 `rp->rio_cnt == 0` 则调用 `read(rp->rio_fd, rp->rio_buf, RIO_BUFSIZE)` 填缓冲（注意判 `EINTR` 重试）；然后从缓冲区复制 `min(n, rio_cnt)` 字节到用户区并调整指针。`rio_readlineb` 逐字节搬运，遇到 `\n` 或 `maxlen-1` 停止并补 `\0`；`rio_readnb` 循环 `rio_read` 直到读满 $n$ 或 EOF。
]

#example("带缓冲的行复制（cpfile.c）")[
  #strong[题目]：下列 `cpfile.c` 用 `Rio_readinitb(&rio, STDIN_FILENO)`、`Rio_readlineb(&rio, buf, MAXLINE)` 与 `Rio_writen(STDOUT_FILENO, buf, n)` 循环复制标准输入到标准输出。说明 `rio_t` 中保存哪些字段、`Rio_readlineb` 的三个停止条件（`maxlen`、EOF、换行）、`Rio_writen` 为什么不会返回短写；与逐字节 `read/write` 相比，系统调用次数如何变化？

  ```c
  int main(int argc, char **argv) {
      int n;
      rio_t rio;
      char buf[MAXLINE];
      Rio_readinitb(&rio, STDIN_FILENO);
      while ((n = Rio_readlineb(&rio, buf, MAXLINE)) != 0)
          Rio_writen(STDOUT_FILENO, buf, n);
      exit(0);
  }
  ```
  `strace -e trace=read,write ./cpfile` 会看到 `read` 每次读入 8192 字节的大块，而不是逐字节；系统调用次数大幅减少。对比 `cpstdin` 的逐字节。作业 10.7 把复制循环改为 `Rio_readnb(&rio, buf, MAXBUF)` 一次 MAXBUF 字节并 `Rio_writen(STDOUT_FILENO, buf, n)`。
]

== 10.4 文件元数据与目录

#defn("元数据（Metadata）与 `stat`")[
  元数据是“关于数据的数据”，由内核为每个文件维护，通过 `stat`（按路径名）或 `fstat`（按已打开 fd）读取：
  ```c
  struct stat {
      dev_t st_dev;        /* 设备 */
      ino_t st_ino;        /* inode 号 */
      mode_t st_mode;      /* 保护位与文件类型 */
      nlink_t st_nlink;    /* 硬链接数 */
      uid_t st_uid;  gid_t st_gid;       /* 所有者 */
      dev_t st_rdev;       /* 设备类型（若为设备 inode） */
      off_t st_size;       /* 文件总大小（字节） */
      unsigned long st_blksize;          /* 文件系统 I/O 块大小 */
      unsigned long st_blocks;           /* 分配的块数 */
      time_t st_atime;     /* 最后访问时间 */
      time_t st_mtime;     /* 最后修改时间 */
      time_t st_ctime;     /* 最后状态改变时间 */
  };
  ```
  类型判断宏：`S_ISREG(st_mode)` 普通文件、`S_ISDIR(st_mode)` 目录；权限检查：`st_mode & S_IRUSR`（用户读）、`S_IWUSR`、`S_IXUSR` 等。
]

#example("`statcheck.c` 与目录读取")[
  #strong[题目]：下列 `statcheck.c` 接收一个命令行路径，调用 `Stat(argv[1], &stat)` 后打印文件类型与当前用户是否可读。说明 `S_ISREG`、`S_ISDIR`、`stat.st_mode & S_IRUSR` 分别判断什么；分别写出运行 `./statcheck statcheck.c`、`chmod 000 statcheck.c` 后再运行、以及 `./statcheck ..` 的输出。若要按已打开的文件描述符查询（作业 10.8 的 `fstatcheck`），应改用哪个函数、参数如何取得？

  ```c
  int main(int argc, char **argv) {
      struct stat stat; char *type, *readok;
      Stat(argv[1], &stat);
      if (S_ISREG(stat.st_mode)) type = "regular";
      else if (S_ISDIR(stat.st_mode)) type = "directory";
      else type = "other";
      if ((stat.st_mode & S_IRUSR)) readok = "yes";
      else readok = "no";
      printf("type: %s, read: %s\n", type, readok);
      exit(0);
  }
  ```
  运行：`./statcheck statcheck.c` -> `type: regular, read: yes`；`chmod 000 statcheck.c` 后 -> `read: no`；`./statcheck ..` -> `type: directory, read: yes`。\
  作业 10.8：`fstatcheck` 用 `fd = atoi(argv[1]); Fstat(fd, &stat);`，其余同上。\
  目录读取（对目录唯一推荐操作）：
  ```c
  DIR *directory; struct dirent *de;
  if (!(directory = opendir(dir_name))) error("Failed to open directory");
  while (0 != (de = readdir(directory)))
      printf("Found file: %s\n", de->d_name);
  closedir(directory);
  ```
]

== 10.5 内核如何表示打开的文件（三张表与重定向）

#figbox("图 10-1 三张表：描述符表 → 打开文件表 → v-node 表")[
  #table(
    columns: (1.15fr, 1.55fr, 1.55fr),
    align: (left, left, left),
    stroke: none,
    [描述符表（每个进程一张）], [打开文件表（所有进程共享）], [v-node 表（所有进程共享）],
    [fd 0 $->$ 终端项], [文件位置、refcnt=1、描述符标志], [v-node：stderr 元数据],
    [fd 1 $->$ 终端项], [\ ], [\ ],
    [fd 2 $->$ 终端项], [\ ], [\ ],
    [fd 3 $->$ 磁盘文件 A], [打开文件项 A：pos, refcnt=1], [v-node：文件 A 大小/类型/权限（stat 信息）],
    [fd 4 $->$ 磁盘文件 B], [打开文件项 B：pos, refcnt=1], [v-node：文件 B],
  )
  #text(size: 8.8pt, fill: rgb("#7A8699"))[fd 是描述符表下标；表项指向打开文件表项（记录当前文件偏移和引用计数）；打开文件表项再指向 v-node（文件元数据）。]
]

#method("四种共享情形（必考）")[
  + #strong[同一进程两次 `open` 同一文件]：得到#hl[两个不同的打开文件表项]（各自独立文件偏移），但指向#hl[同一个 v-node]（同一磁盘文件）。两个 fd 的读写互不影响偏移。
  + #strong[`fork` 继承]：子进程得到父进程描述符表的副本，父子 fd 指向#hl[同一打开文件表项]，该项引用计数 +1；因此父子#hl[共享文件偏移]——父读一个字节，子再读会从下一个字节开始；写入也可能交错。
  + #strong[`dup2(oldfd, newfd)`]：把当前进程 fd 表的 `newfd` 项复制成 `oldfd` 项（若 `newfd` 已打开则先关闭）。结果两个 fd 指向#hl[同一打开文件表项]（共享偏移）；旧 `oldfd` 表项的引用计数增加，被替换的旧表项引用计数减少（可能关闭文件）。
  + #strong[I/O 重定向]：shell 执行 `ls > foo.txt` 时在子进程（`fork` 之后、`execve` 之前）做：`fd = open("foo.txt", O_WRONLY|O_CREAT|O_TRUNC, 0666); dup2(fd, STDOUT_FILENO); close(fd);` 此后 stdout（fd 1）写入就进文件。`execve` 保留打开的文件描述符，因此 ls 的输出进入 foo.txt。
]

#example("习题 10.6：分配最小可用描述符")[
  #strong[题目]：写出下列程序的输出并说明 Linux 如何分配文件描述符：`fd1=Open("foo.txt"); fd2=Open("bar.txt"); Close(fd2); fd2=Open("baz.txt"); printf("fd2 = %d")`。
  进程初始占用 0、1、2；`fd1` 得到 3；`fd2` 得到 4；`close(4)` 释放 4；再次 `open` 分配#hl[最小可用]的 4。输出 `fd2 = 4`。
]

#example("三连击：`dup2`/`dup`/`fork` 后的读写结果（课件 Extra Slides / 复习课）")[
  #strong[题目]：文件 `f` 内容为 `abcde`。对下列三个程序分别写出 `c1,c2,c3`（或父子输出/最终文件内容），并说明每一步 `open/dup2/dup/fork/read/write` 作用于哪个打开文件表项、文件偏移如何变化。（1）三次 `open` 后 `dup2(fd2,fd3)`；（2）`open` 后读 1B、`fork` 后父子各读 1B；（3）`O_TRUNC/O_APPEND/dup` 写入序列。
  ```c
  fd1 = Open(fname, O_RDONLY, 0);
  fd2 = Open(fname, O_RDONLY, 0);
  fd3 = Open(fname, O_RDONLY, 0);
  Dup2(fd2, fd3);
  Read(fd1, &c1, 1); Read(fd2, &c2, 1); Read(fd3, &c3, 1);
  ```
  fd1、fd2、fd3 原本是三个独立打开文件项（偏移各自为 0）。`dup2(fd2, fd3)` 后 fd3 与 fd2 共享同一打开文件项、同一偏移。`Read(fd1)` 从 fd1 的偏移 0 读得 `'a'`（fd1 偏移变 1）；`Read(fd2)` 从 fd2 偏移 0 读得 `'a'`（fd2/fd3 共享偏移变 1）；`Read(fd3)` 从共享偏移 1 读得 `'b'`。输出 `c1 = a, c2 = a, c3 = b`。

  #strong[程序 2（ffiles2）：`fork` 共享打开文件] 文件 `abcde`，`fd1` 在 `fork` 前打开且先读 1 字节保存到 `c1`。
  ```c
  fd1 = Open(fname, O_RDONLY, 0);
  Read(fd1, &c1, 1);
  if (fork()) { /* 父 */ sleep(s);     Read(fd1, &c2, 1); printf("Parent: c1=%c, c2=%c\n", c1, c2); }
  else        { /* 子 */ sleep(1-s);   Read(fd1, &c2, 1); printf("Child: c1=%c, c2=%c\n",  c1, c2); }
  ```
  `fork` 后父子 fd1 指向同一打开文件项（共享偏移，此时偏移=1）；两者都有 `c1='a'`。`s = getpid() & 1` 使一个 sleep(0) 另一个 sleep(1)：先醒的读到偏移 1 的 `'b'`，后醒的读到偏移 2 的 `'c'`。于是两行输出分别是 `c1=a, c2=b` 与 `c1=a, c2=c`，谁是父谁是子取决于 `getpid()` 奇偶（可能两种组合都出现，因为父子各自 pid 不同奇偶）。

  #strong[程序 3（ffiles3）：`O_APPEND` + `dup`] 初始空文件。
  ```c
  fd1 = Open(fname, O_CREAT|O_TRUNC|O_RDWR, S_IRUSR|S_IWUSR);
  Write(fd1, "pqrs", 4);
  fd3 = Open(fname, O_APPEND|O_WRONLY, 0);
  Write(fd3, "jklmn", 5);
  fd2 = dup(fd1);        /* 分配新 fd 号，共享 fd1 的打开文件项 */
  Write(fd2, "wxyz", 4);
  Write(fd3, "ef", 2);
  ```
  逐步：`Write(fd1,"pqrs")` $->$ 文件 `pqrs`（fd1 项偏移 4）；`fd3` 以 `O_APPEND` 打开，`Write(fd3,"jklmn")` 追加 $->$ `pqrsjklmn`（长度 9，fd3 项偏移 9）；`dup(fd1)` 后 fd2 与 fd1 共享项（偏移仍 4）；`Write(fd2,"wxyz")` 从偏移 4 写，覆盖原来的 `jklm` $->$ `pqrswxyzn`（长度仍 9，共享项偏移 8）；`Write(fd3,"ef")` 因 `O_APPEND` 强制写到文件末尾（偏移 9）$->$ 最终文件 `pqrswxyznef`（11 字节）。
]

#example("习题 10.9：`fstatcheck 3 < foo.txt` 为什么 EBADF")[
  #strong[题目]：shell 在子进程 `fork` 之后、`execve` 之前需要实现输入重定向 `fstatcheck 3 < foo.txt`。写出这段重定向的伪代码（`Open/Dup2/Close`），并解释为什么 `fstatcheck 3` 最终报 `EBADF`。
  ```c
  if (Fork() == 0) {
      int fd = Open("foo.txt", O_RDONLY, 0);  /* 假设得到 fd 3 */
      Dup2(fd, STDIN_FILENO);                 /* fd 0 现在指向 foo.txt */
      Close(fd);                              /* 关闭临时 fd 3 */
      Execve("fstatcheck", argv, envp);       /* argv[1] 仍是 "3" */
  }
  ```
  子进程描述符表里只有 fd 0（以及 1、2）有效，fd 3 已被关闭；`fstatcheck` 执行 `fstat(3, &stat)` 得到 `EBADF`（Bad file descriptor）。重定向的目标是编码 0（标准输入），而不是 3。
]

#example("习题 10.10：不改复制循环，增加可选输入文件")[
  #strong[题目]：作业 10.10：原 `cpfile.c` 的复制循环固定从 `STDIN_FILENO` 读取，要求不修改原循环，只插入新代码，使程序在 `argc==2` 时复制 `argv[1]`、否则复制标准输入。写出插入的代码并解释 `dup2` 如何让原循环复用。
]

== 10.6 标准 I/O 与三种 I/O 的比较

#defn("标准 I/O（stdio）流")[
  C 标准库 `libc.so` 提供更高层的 I/O：`fopen/fclose`（打开/关闭）、`fread/fwrite`（按字节读/写）、`fgets/fputs`（按行）、`fscanf/fprintf`（格式化）。标准 I/O 把打开的文件建模为#hl[流（stream）]，即“文件描述符 + 内存缓冲区”的抽象；C 程序启动时自动打开三个流（`stdio.h`）：`stdin`（fd 0）、`stdout`（fd 1）、`stderr`（fd 2），类型为 `FILE *`。
]

#note("为什么需要缓冲：`printf` 背后的系统调用")[
  应用常逐字符读写（`getc/putc`、`fgets` 按行），若每次都直接 `read/write` 系统调用（每次 $>$ 10000 时钟周期）代价太高。标准 I/O 做法：用 Unix `read` 一次抓一大块到用户空间缓冲区，用户函数逐字节从缓冲区取，空了再填充。#key[刷出（flush）时机]：遇到换行 `\n`、调用 `fflush`、调用 `exit`、或从 `main` 返回时，把缓冲区写到输出 fd。\
  `strace ./hello`（其中循环 `printf("h") ... printf("\n"); fflush(stdout);`）会看到只有一次 `write(1, "hello\n", 6)`，而不是 6 次 `write`。
]

#table(
  columns: (1.1fr, 1.85fr, 1.85fr),
  align: (left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([包], [优点], [缺点 / 适用]),
  [Unix I/O], [最通用、开销最低；所有其他 I/O 包的底层；可访问文件元数据（stat）；#hl[异步信号安全]，可用于信号处理函数], [处理短读/短写繁琐易错；高效读文本行需要缓冲，自己实现也易错],
  [标准 I/O（stdio）], [缓冲提高效率（减少系统调用）；自动处理短读/短写；格式化和按行方便], [不提供访问元数据的函数；#key[不是异步信号安全]；#key[不适合网络套接字]（流与套接字限制的交互问题）],
  [RIO], [无缓冲 `rio_readn/writen` 自动处理短读；缓冲 `rio_readlineb/readnb` 线程安全且可交错；专为网络设计], [只提供基本输入输出（无格式化/元数据）；`rio_readn` 与缓冲函数不能混用],
)

#method("如何选择 I/O 函数（课件结论）")[
  + 一般原则：能用最高层就用最高层（多数 C 程序只用标准 I/O 就能完成工作），但必须理解所用函数的行为。
  + 磁盘/终端文件 $->$ #strong[标准 I/O]。
  + 信号处理函数内部 $->$ #strong[原始 Unix I/O]（`read/write` 异步信号安全；标准 I/O 不是）。
  + 极少数追求极致性能的场合 $->$ 原始 Unix I/O。
  + 网络套接字读写 $->$ #strong[RIO]，#key[避免对套接字使用标准 I/O]。
]

#warn("二进制文件的三条禁令")[
  处理二进制文件时#key[绝不要使用]：① 面向文本的 I/O（`fgets`、`scanf`、`rio_readlineb`），它们会解释 EOL（`\n`/`\r\n`）与 NUL；② 字符串函数 `strlen/strcpy/strcat`，它们把字节 0（`\0`）当作字符串结束；③ 依赖“文件是文本行”的假设。应使用 `fread/fwrite`、`read/write`、`rio_readn/rio_readnb` 按字节计数读写。
]

#extend("kilo 编辑器：把第 10 章用到极致（作业拓展）")[
  + #strong[终端原始模式]：标准终端默认规范模式（Canonical Mode，按行缓冲、自动回显、处理 Ctrl-C/Z）。kilo 的 `enableRawMode` 用 `tcgetattr/tcsetattr` 操作 `termios`：关闭 `ICANON`（关闭行缓冲）、`ECHO`（关闭回显）、`IXON`（关闭 Ctrl-S/Q 流控）、`ISIG`（关闭 Ctrl-C/Z 信号）；设置 `VMIN=0`、`VTIME=1` 使 `read(STDIN_FILENO,&c,1)` 带 100ms 超时、非阻塞轮询按键。
  + #strong[追加缓冲区 abuf]：把 VT100 控制序列（隐藏光标 `\x1b[?25l`、光标归位 `\x1b[H`、输出文本、显示光标 `\x1b[?25h`）先在用户空间拼接，最后#hl[一次 `write(STDOUT_FILENO, ab.b, ab.len)`] 刷整屏——印证用户级缓冲减少系统调用与闪烁。
  + #strong[文件持久化]：`open(path, O_RDWR|O_CREAT, 0644)`、`ftruncate` 截断旧内容、循环 `write` 写入各行与换行；所有系统调用检查返回值，负值用 `perror` 报错——教科书式的“检查每个系统调用返回值”。
  + #strong[感悟]：“一切皆文件”让终端字符设备与磁盘文件共用 `read/write`；缓冲设计直接决定交互体验。
]

== 10.7 典型例题与易错点

#example("例题 1：`dup2` 的效果与引用计数")[
  #strong[题目]：进程已打开 fd 0/1/2 与 fd 3（文件 A）。执行 `dup2(3,1)` 后：fd 1 原终端打开文件项的引用计数如何变化？fd 1 现在与哪个 fd 共享打开文件项与文件偏移？此后 `printf("hi")` 输出到哪里？再 `close(3)` 后 fd 1 还能写文件 A 吗？
]

#example("例题 2：fork 后文件偏移共享")[
  #strong[题目]：父进程 `fd=open("f",O_RDONLY)` 后 `fork`；文件内容为 `abcdef...`。子进程先 `read(fd,buf,3)`，父进程 `wait` 后再 `read(fd,buf,3)`。父子各自读到什么？说明原因；若希望父子独立读取，应如何修改打开方式？
]

#example("例题 3：RIO 与 `read` 的比较")[
  #strong[题目]：文件长度 100 字节、`RIO_BUFSIZE=8192`。调用 `Rio_readlineb(&rio,buf,10)` 第一次可能触发哪次 `read` 系统调用（长度与返回值）？后续调用还会系统调用吗？若随后混用无缓冲的 `Rio_readn(fd,...)`，会丢失哪部分数据、为什么？
]

#warn("第 10 章高频易错点")[
  + #key[`read/write` 返回的 `nbytes < n` 是短读/短写，不是错误]（EOF 是 0）；只有返回 $-1$ 才是错误，且 `EINTR` 应重试。
  + `rio_readn` #key[只在 EOF 返回短计数]；`rio_writen` 永不返回短计数；`rio_readlineb` 包含换行符并在末尾补 `\0`；`rio_readnb` 不补 `\0`。
  + 有缓冲 RIO 与无缓冲 `rio_readn` #key[不能在同一 fd 上混用]；`rio_readlineb` 与 `rio_readnb` 可以交错。
  + `open` 返回#key[最小可用] fd；`dup2(old,new)` 若 `new` 已打开会先关闭它；`dup` 分配新 fd 并共享打开文件项。
  + `fork` 后父子 fd 指向同一打开文件项 $->$ #key[共享文件偏移]；两次独立 `open` 同一文件 $->$ #key[独立偏移]（共享 v-node，不共享打开文件项）。
  + `O_APPEND` 每次写之前把偏移移到文件末尾；普通 `write` 从当前偏移写（`dup` 共享的偏移不会因读/写到末尾而自动追加）。
  + 标准 I/O 有#key[用户态缓冲]：不 `fflush`/`exit` 可能看不到输出（尤其是 `fork` 前缓冲：父子各有一份缓冲会重复输出！）；`printf` 不是异步信号安全；不能用于套接字。
  + `stat` 与 `fstat` 区别在参数（路径 vs fd）；`st_mode` 要配合 `S_ISREG/S_ISDIR` 宏；读权限位用 `& S_IRUSR`。
  + EOL：Linux 文本用 `\n`，HTTP/Windows 用 `\r\n`；二进制文件不能交给按行/字符串函数。
  + 关闭已关闭的 fd 在多线程下可能误关其他线程刚复用的 fd；关闭最后一个引用才真正释放打开文件项（`refcnt` 降到 0），`close` 失败也要检查。
]

#extend("系统级 I/O 与真实系统")[
  + #strong[虚拟文件系统]：`/proc`、`/sys`、设备文件、管道、套接字都通过 v-node/file 抽象接入同一套 `open/read/write`；第 11 章的套接字就是“文件描述符”。
  + #strong[缺页与 I/O]：文件读写经过页缓存（page cache），`mmap` 直接映射页缓存；`O_DIRECT`、`fsync`、`io_uring` 是对高性能/持久化的进一步控制。
  + #strong[网络服务器选型]：第 11 章 Tiny 用 RIO 写套接字；第 12 章并发服务器每个连接一个进程/线程，都要记得关闭不用的 fd（父关 `connfd`、子关 `listenfd`），否则描述符泄漏。
  + #strong[安全]：fd 复用导致的 use-after-close、继承 fd 泄漏给子进程（`O_CLOEXEC`）、TOCTOU 等是系统编程常见漏洞来源。
]



== 易混对比与条件失效（速查卡）

#table(
  columns: (1.05fr, 1.75fr, 1.7fr),
  align: (left, left, left),
  fill: (_, y) => if y == 0 { rgb("#E8EEF6") },
  table.header([易混点], [正确区分], [条件失效会怎样]),
  [两次 open vs fork vs dup2], [两次 open=两个打开文件项（独立偏移）；fork/dup2=同一打开文件项（共享偏移）], [以为 fork 后文件偏移各自独立 $->$ 读到错误字节],
  [短读 vs 错误], [返回 $0 <= n <$ 请求字节是短读；$-1$ 才错误；0 是 EOF], [把短读当错误退出，或忽略短读导致网络数据截断],
  [RIO 缓冲 vs 无缓冲], [`rio_readlineb/readnb` 用 `rio_t` 缓冲，`rio_readn` 直接读内核], [混用后缓冲吞掉多余数据，后续读到错位内容],
  [stdio 缓冲 vs 系统调用], [stdio 在用户空间缓冲；`printf` 不一定立即 write], [fork 前未 `fflush` 导致输出重复；信号处理中 `printf` 不安全],
  [统一 fd 编号], [`open` 总返回当前最小空闲 fd；`dup2` 指定目标], [`fstatcheck 3 < foo` 以为 fd 3 是文件（实际重定向是 0）],
)

#chsend(
  [fd 0/1/2；open 取最小可用 fd；read/write 短读短写非错误（EINTR 重试）；RIO：readn/writen 无缓冲、readlineb/readnb 带缓冲且不混用；三张表：fd 表→打开文件表（file pos/refcnt）→v-node；两次 open 独立、fork/dup2 共享打开文件项；重定向 open+dup2+close；stdio 缓冲换行/fflush/exit 刷，fork 前要刷，非异步信号安全不用于套接字；二进制禁用按行/字符串函数；信号处理用 Unix I/O，网络用 RIO，磁盘终端用 stdio。],
  [三张表/dup2 10.2｜RIO 10.1｜stdio 10.3｜完整题见《作业精讲》第 10 章],
  [① `open` 返回什么 fd？② `fork` 后父子读同一文件为何接着读？③ `rio_readlineb` 与 `rio_readn` 能混用吗？④ 为什么 `printf("hi")` 后 fork 可能输出两次 hi？⑤ `fstatcheck 3 < foo.txt` 为何 EBADF？],
  [① 当前最小可用非负整数 ② 父子 fd 指向同一打开文件项，共享 file pos ③ 不能，缓冲会预读推进内核偏移 ④ stdio 缓冲被 fork 复制，父子 exit 各刷一次 ⑤ shell 把 foo 重定向到 fd 0 并关闭临时 fd 3，fstat(3) 找不到打开文件],
)
