# Use One Tool from AI apps (MCP)

Claude, Cursor and other AI apps can use One Tool's tools. You ask in plain words, for example "make the photos in my Downloads smaller", and the AI app asks One Tool to do the job on your Mac.

This works through MCP, the Model Context Protocol.

## Set it up

1. Open One Tool, then press **⌘,** to open Settings.
2. Under **AI apps**, click **Copy Setup for AI Apps**.
3. Paste the setup into your AI app:
   - **Claude desktop app:** Settings → Developer → Edit Config. Paste it into `claude_desktop_config.json`, then restart Claude.
   - **Claude Code:** run `claude mcp add one-tool -- "/Applications/One Tool.app/Contents/MacOS/One Tool" --mcp`
   - **Other apps:** paste it where the app lists its MCP servers.

The setup looks like this:

```json
{
  "mcpServers": {
    "one-tool": {
      "command": "/Applications/One Tool.app/Contents/MacOS/One Tool",
      "args": ["--mcp"]
    }
  }
}
```

## The tools

| Tool | What it does |
|---|---|
| `compress_image` | Makes images smaller. Skips any that are already small. |
| `convert_image` | Converts images to JPEG, PNG, HEIC, AVIF, TIFF, GIF or BMP. |
| `remove_background` | Cuts the person, pet or object out of photos. |
| `remove_photo_info` | Removes the location, camera and date from photos. |
| `combine_pdfs` | Combines PDFs and images into one PDF. |
| `pdf_to_text` | Gets all the text from a PDF, and reads scanned pages too. |
| `fit_to_size` | Makes an image, PDF or video fit under a size, such as 10 MB. |
| `read_qr` | Reads QR codes and barcodes in an image. |
| `make_qr` | Makes a QR code from text or a link. |

## Privacy

1. Every job still runs on your Mac. One Tool never uploads your files.
2. Originals are never changed. Results are new files next to the originals.
3. The AI app does see file names and any text a tool returns, such as the text from a PDF.

## How it works

`One Tool --mcp` starts One Tool without a window. It reads one request per line and writes one answer per line. The code is in `Packages/OneToolKit/Sources/OneToolKit/MCP/MCPServer.swift`.

To add a tool, add one `Tool(...)` entry to the `tools` list in that file.
