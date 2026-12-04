// CallMap mark: a "C" ring around an amber map waypoint, with call arcs leaving through the C's opening.
module.exports = function mark({small=false, bg=true}={}) {
  const BG1='#0C1C21', BG2='#173A40', MINT='#3DDCC4', AMBER='#FFB627', CONT='#2A6B70';
  const cy=256;
  const P=(r,deg)=>[cx+r*Math.cos(deg*Math.PI/180), cy+r*Math.sin(deg*Math.PI/180)].map(v=>v.toFixed(1)).join(' ');
  const arc=(r,a0,a1,large)=>`M ${P(r,a0)} A ${r} ${r} 0 ${large} 1 ${P(r,a1)}`;
  const rC=small?140:138, gap=small?50:48, sw=small?56:44;
  const rOut=small?214:250;
  // group spans cx-rC-sw/2 .. cx+rOut+sw/2; put its centre on 256
  const cx=256-(rOut-rC)/2;
  const contours = small ? '' : `
   <g fill="none" stroke="${CONT}" stroke-width="6" opacity=".7" stroke-linecap="round">
    <path d="M-10 70 C90 40 170 90 270 60 S 430 20 520 50"/>
    <path d="M-10 455 C80 430 180 470 280 440 S 440 400 520 425"/>
    <path d="M-10 500 C90 480 200 510 300 488 S 450 460 520 470" opacity=".6"/>
   </g>`;
  const d=small?62:54;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${BG2}"/><stop offset="1" stop-color="${BG1}"/></linearGradient>
    <clipPath id="c"><rect width="512" height="512" rx="${small?96:112}"/></clipPath>
  </defs>
  ${bg?`<g clip-path="url(#c)"><rect width="512" height="512" fill="url(#g)"/>${contours}</g>
  <rect x="${small?6:4}" y="${small?6:4}" width="${small?500:504}" height="${small?500:504}" rx="${small?92:108}" fill="none" stroke="${MINT}" stroke-opacity="${small?.5:.3}" stroke-width="${small?12:6}"/>`:''}
  <g fill="none" stroke-linecap="round" stroke-width="${sw}" stroke="${MINT}">
    <path d="${arc(rC,gap,360-gap,1)}"/>
    <path d="${arc(small?214:194,-27,27,0)}"/>
    ${small?'':`<path d="${arc(250,-22,22,0)}" stroke-opacity=".6"/>`}
  </g>
  <path d="M ${cx} ${cy-d} L ${cx+d} ${cy} L ${cx} ${cy+d} L ${cx-d} ${cy} Z" fill="${AMBER}" stroke="${AMBER}" stroke-width="${small?14:10}" stroke-linejoin="round"/>
  ${small?'':`<circle cx="${cx}" cy="${cy}" r="13" fill="${BG1}"/>`}
</svg>`;
};
