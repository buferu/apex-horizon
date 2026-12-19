shader_type spatial;
render_mode cull_disabled;
uniform bool night;
varying vec3 world;
float hash(vec2 p) { return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453); }
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
    vec2 grid=UV/vec2(2.85,3.2);
    vec2 tile=fract(grid);
    float seed=hash(vec2(UV2.x,1.));
    vec3 stone=mix(vec3(.16,.145,.125),vec3(.39,.405,.42),seed);
    vec2 window=abs(tile-vec2(.5,.52));
    float glass=step(window.x,.30)*step(window.y,.265)*step(.013,window.x)*step(.013,abs(tile.y-.65))*step(1.,UV2.y);
    float frame=step(window.x,.325)*step(window.y,.295);
    vec2 joint=smoothstep(vec2(.002),vec2(.016),min(tile,1.-tile));
    float patina=.92+.08*sin(world.x*3.+world.z*7.);
    float lit=step(.73,hash(floor(grid)+UV2.xx));
    vec3 pane=mix(vec3(.025,.045,.068),vec3(.1,.14,.18),tile.y);
    ALBEDO=mix(mix(stone*(.65+.35*joint.x*joint.y)*patina,vec3(.06),frame),pane,glass);
    ROUGHNESS=mix(.81,.17,glass);
    METALLIC=.3*glass;
    EMISSION=vec3(1.,.61,.27)*glass*lit*(night ? 1.25 : .025);
}
