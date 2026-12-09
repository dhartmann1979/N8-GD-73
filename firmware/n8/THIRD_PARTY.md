# Fremdcode in firmware/n8

Teile von `dmr_hw.c` (DMR-Grundeinstellung, Empfangsneustart, Sprachzugriff je Zeitschlitz, Auswertung von RX_TYPE_INFO) und `audio.c` (FM-Empfang über den HR_C7000) sind aus RadioFoundry übernommen und angepasst: https://github.com/RadioFoundry/RadioFoundry (`drivers/modem/hrc7000/hrc7000.c`, `hrc7000_dmr.c`, `docs/spec/modem-hrc7000.md`). Lizenz von RadioFoundry:

```
MIT License

Copyright (c) 2026 The RadioFoundry Authors (see AUTHORS)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
