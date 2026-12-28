# DPT-RP1 MCP Server (Docker)

面向 **Sony DPT-RP1** 电子纸的常驻型 Streamable HTTP MCP Server（Docker 版），专为 24 小时运行的 Mac mini + **Hermes Agent**（以及 Claude / Cursor 等支持 MCP 的客户端）设计。

直接复用 [`DPT-RP1-Digital-Paper-document-manager`](https://github.com/vrpolice/DPT-RP1-Digital-Paper-document-manager) 的 `~/.dptrp1/` 配对凭据与 `dpt-rp1-py`（同一 pinned commit），无需重新配对。

## 特性

- **零重新配对**：只读挂载宿主机 `~/.dptrp1`（`deviceid.dat`、`privatekey.dat`、`config`）。
- **串行锁保护**：内置线程锁，避免 DPT-RP1 并发认证导致 session cookie 失效。
- **三种上传方式**：
  - `dpt_upload_local_pdf`：上传本地 PDF（自动把宿主机路径如 `/Users/xxx/Downloads/a.pdf` 映射到容器目录）。
  - `dpt_upload_pdf_from_url`：直接传在线 PDF 链接（如 arXiv PDF），容器下载并推到电子纸。
  - `dpt_upload_pdf_base64`：跨机器/远程调用直接传 Base64 PDF。
- **完整目录管理与删除保护**：`dpt_status`、`dpt_list_library`、`dpt_create_folder`、`dpt_rename_folder`、`dpt_download_pdf`；`dpt_delete_document` / `dpt_delete_folder` 必须传 `confirm=True` 才会执行。
- **24/7 常驻运行**：`restart: unless-stopped` + `/health` 健康检查。

---

## 快速开始（Mac mini）

### 1. 给电子纸固定局域网 IP（推荐）

由于 macOS 上的 Docker 运行在 Linux 虚拟机内，局域网 mDNS 自动发现通常无法穿透容器网络。建议在路由器里给 DPT-RP1 绑定一个**静态 DHCP IP**，或者直接使用 `~/.dptrp1/config` 中已经保存好的 `DPT_ADDR`。

### 2. 配置环境变量并启动容器

```bash
cp .env.example .env
# 按需编辑 .env（例如填入固定 DPT_ADDR 或修改 HOST_UPLOADS_DIR）

# 直接拉取 GHCR 预构建镜像启动（支持 linux/arm64 与 linux/amd64）：
docker compose pull && docker compose up -d

# 如需从本地源码自行构建：
# docker compose up -d --build
```

检查健康状态：

```bash
curl http://127.0.0.1:18765/health
# {"status":"ok","service":"dpt-rp1-mcp"}
```

---

## 接入 Hermes Agent

### 方式一：命令行一键添加

```bash
hermes mcp add dpt-rp1 --url http://127.0.0.1:18765/mcp
```

### 方式二：手动写入 `~/.hermes/config.yaml`

```yaml
mcp_servers:
  dpt-rp1:
    url: "http://127.0.0.1:18765/mcp"
```

如果开启了 `MCP_AUTH_TOKEN`（例如要让局域网或 Tailscale 上的其他机器访问）：

```yaml
mcp_servers:
  dpt-rp1:
    url: "http://<macmini-ip>:18765/mcp"
    headers:
      Authorization: "Bearer <你的-MCP_AUTH_TOKEN>"
```

修改后在 Hermes 会话中运行 `/reload-mcp`（或重启 Hermes），用 `hermes mcp list` 验证工具已加载。

---

## 运行单元测试

```bash
docker run --rm -v "$PWD/tests:/app/tests:ro" dpt-rp1-mcp:latest python -m unittest discover -s tests -v
```
