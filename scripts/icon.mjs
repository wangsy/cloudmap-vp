// 앱 아이콘 세 층. 층층이 쌓인 판 위에 블록이 선 모습이다.  node scripts/icon.mjs <둘 곳>  이 SVG 셋을 쓴다. swift scripts/svg2png.swift 로 1024 점 PNG 를 뽑는다
import { writeFileSync } from 'node:fs'
const C = Math.cos(Math.PI / 6), S = 0.5, P = (x, y, z) => [512 + (x - z) * C, 560 + (x + z) * S - y]
const poly = (ps, fill) => `<polygon points="${ps.map((p) => P(...p).map((v) => v.toFixed(1)).join(',')).join(' ')}" fill="${fill}" stroke="${fill}" stroke-width="6" stroke-linejoin="round"/>`
const slab = (x, z, w, d, y, h, top, left, right) => poly([[x, y + h, z], [x + w, y + h, z], [x + w, y + h, z + d], [x, y + h, z + d]], top) + poly([[x, y, z + d], [x + w, y, z + d], [x + w, y + h, z + d], [x, y + h, z + d]], left) + poly([[x + w, y, z], [x + w, y, z + d], [x + w, y + h, z + d], [x + w, y + h, z]], right)
const svg = (body) => `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">${body}</svg>`
const out = process.argv[2]
writeFileSync(`${out}/back.svg`, svg(`<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1b2a5e"/><stop offset="1" stop-color="#4f6fc0"/></linearGradient></defs><rect width="1024" height="1024" fill="url(#g)"/>`))
writeFileSync(`${out}/middle.svg`, svg(slab(-270, -270, 540, 540, -60, 46, '#fafaff', '#a9a5e0', '#8f8ad4') + slab(-215, -215, 400, 430, -14, 40, '#e3f7f0', '#7fcdb7', '#5fbda3')))
writeFileSync(`${out}/front.svg`, svg(slab(-165, -165, 130, 130, 26, 120, '#ffffff', '#d3dae8', '#b8c2d6') + slab(15, -120, 120, 120, 26, 210, '#e8604c', '#c74634', '#a13627') + slab(-120, 50, 150, 120, 26, 90, '#f7cf63', '#e0a106', '#b98503')))
