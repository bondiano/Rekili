// Standalone WebGL 2 renderer for the supplied quantized lair meshes.
async function loadLairMesh(gl, data, textures, alt = data) {
    const vertex = `#version 300 es
        layout(location=0) in vec3 position;
        layout(location=1) in vec3 normal;
        layout(location=2) in vec3 posePosition;
        layout(location=3) in vec3 poseNormal;
        layout(location=4) in vec2 uv;
        layout(location=5) in vec3 baked;
        layout(location=6) in vec2 uvDetail;
        layout(location=7) in float weight;
        uniform mat4 model, vp;
        uniform float pose;
        out vec3 world, surface, light;
        out vec2 texCoord;
        out vec2 detailCoord;
        out float detailWeight;
        void main() {
            vec4 p = model * vec4(mix(position, posePosition, pose), 1.0);
            world = p.xyz;
            surface = transpose(inverse(mat3(model))) * mix(normal, poseNormal, pose);
            light = baked;
            texCoord = uv / 1024.0;
            detailCoord = uvDetail / 1024.0;
            detailWeight = weight;
            gl_Position = vp * p;
        }`;
    const fragment = `#version 300 es
        precision highp float;
        in vec3 world, surface, light;
        in vec2 texCoord;
        in vec2 detailCoord;
        in float detailWeight;
        uniform sampler2D diffuse, detail;
        uniform vec3 tint, eye;
        uniform bool cave, cutout, fissure, dual, raid, env, translucent, bakeDepth;
        uniform vec3 accent, fog;
        uniform vec4 spots[6];
        uniform vec2 direction;
        uniform int mode, count;
        uniform float distanceScale, floorY;
        uniform float time;
        out vec4 color;
        float activeTime(float t, float finish) {
            return smoothstep(1.95, 2.3, t) * (1.0 - smoothstep(finish, finish + 0.8, t));
        }
        float circle(float d, float r) {
            return exp(-abs(d-r)*44.) + .19 * (1.-smoothstep(r-.09,r+.01,d));
        }
        vec3 terrainColor(vec3 rgb) {
            float scale = max(1., spots[0].w * 2.);
            vec2 p = (world.xz - spots[0].xz) / scale;
            float zone = 0.;
            for(int i=0; i<6; i++){
                if(i>=count) break;
                float dist = length(world.xz-spots[i].xz) / spots[i].w;
                float shadow = exp(-dist*dist*1.35) * (1.-smoothstep(.15,3.,abs(world.y-spots[i].y)));
                rgb *= 1.-.78*shadow;
                if (mode == 6 && i > 0) zone += circle(dist*.42,.51);
                if (mode == 9) zone += circle(dist*.42,.57+.045*sin(time*3.));
            }
            float d=length(p);
            float u=dot(p,direction);
            float v=dot(p,vec2(-direction.y,direction.x));
            float turn=atan(p.y,p.x);
            if(mode==1) zone = circle(d,.5+mod(time*.46,1.9))+.16*circle(d,2.4);
            if(mode==2) zone = circle(abs(v)-u*.48,.012)*smoothstep(.18,.5,u)*(1.-smoothstep(2.8,3.2,d));
            if(mode==3) {
                for(int i=0;i<5;i++){
                    float a=float(i)*1.2566+0.54;
                    zone+=circle(length(p-vec2(cos(a),sin(a))*1.45),.36+.07*sin(time*3.));
                }
            }
            if(mode==4) zone = circle(abs(v+u*.36*sin(time*1.6)),.27)*(1.-smoothstep(2.7,3.8,d));
            if(mode==5) zone = smoothstep(.6,.98,sin(turn*4.+time*3.-d*8.))*.53*(1.-smoothstep(.5,2.3,d));
            if(mode==7) zone = circle(d,.95)+.5*circle(d,.95+mod(-time*.56,1.1));
            if(mode==8) zone = exp(-6.*abs(sin(turn*3.5+sin(11.*d)*.2+sin(d*20.)*.08)))*smoothstep(.1,.45,d)*(1.-smoothstep(2.,3.,d));
            if(mode==10) {
                float sweep=sin(time*1.1)*.84;
                zone=(circle(abs(v+u*sweep),.19)+circle(abs(u-v*sweep),.19))*(1.-smoothstep(2.7,3.8,d));
            }
            float mask = 1.-smoothstep(.42*scale,scale,abs(world.y-floorY));
            return rgb + accent*zone*mask*(.3+.64*activeTime(time,6.35));
        }
        vec3 floorLighting(vec3 rgb) {
            float t = mod(time, 9.0);
            float lift = smoothstep(9.,10.25,time) * (1. - smoothstep(18.,19.25,time));
            vec2 q = world.xz;
            vec2 p = (q + vec2(1.4,0.)) / vec2(7.5,4.1);
            rgb *= 1. - (.77 - .51 * lift) * exp(-dot(p,p));
            float floorMask = 1. - smoothstep(1.5,4.,world.y);
            float heat = 0.;
            if(time < 9.) {
                // Cone in front of the mouth and shorter tail sweep.
                float d = abs(q.y) - max(.45, abs(q.x) * .44);
                float zone = smoothstep(4.,8.,abs(q.x));
                heat = zone * (.39 * (1.-smoothstep(-.2,.25,d)) + exp(-abs(d)*6.));
                heat *= activeTime(t,4.2);
            } else if(time < 18.) {
                float d = abs(q.y) - 4.2;
                float stripe = smoothstep(-1.,1.,sin(q.x*1.3 + q.y*.7 - 2.8*t));
                heat = (.41 + .18*stripe) * (1.-smoothstep(-.4,.4,d)) + exp(-abs(d)*4.);
                heat += 1.1 * exp(-abs(q.x - (t-4.)*12.)*.65) * (1.-smoothstep(-.1,.4,d));
                heat *= activeTime(t,5.3);
            } else {
                // Brighten the cracks in the supplied lair floor.
                float wave = abs(length(q) - (t-1.1)*12.);
                heat = (fissure ? 1.65 : 0.) * activeTime(t,5.3) + .75 * exp(-wave);
            }
            return rgb + vec3(1.,.24,.028) * floorMask * heat * (.94+.09*sin(8.*t));
        }
        void main() {
            vec4 texel = texture(diffuse, texCoord);
            if(dual) texel.rgb=mix(texel.rgb,texture(detail,detailCoord).rgb,detailWeight);
            if (cutout && texel.a < 0.48) discard;
            vec3 n = dot(surface,surface) < .001 ? normalize(cross(dFdx(world),dFdy(world))) : normalize(surface);
            vec3 v = normalize(eye - world);
            float key = max(dot(n, normalize(vec3(0.52, 0.82, 0.46))), 0.0);
            vec3 rgb;
            if (raid && env) {
                vec3 rgbBase=texel.rgb*(cave ? .53 + light*.84 + .12*key : vec3(.82+.35*key));
                rgb=terrainColor(rgbBase);
                float f=length(world-eye)/distanceScale;
                rgb=mix(rgb, fog, .89*smoothstep(1.05,5.25,f));
            } else if (cave) {
                // Preserve the supplied cave's baked lighting without crushing the shadows.
                rgb = floorLighting(texel.rgb * (0.46 + light * 0.82 + key * 0.14));
            } else {
                float edge = pow(1.0 - clamp(abs(dot(n, v)), 0.0, 1.0), 2.8);
                vec3 warm = vec3(0.83, 0.69, 0.54) * key;
                rgb = texel.rgb * (vec3(0.75, 0.72, 0.82) + warm);
                rgb += (raid ? .22*accent + vec3(.12,.12,.17) : vec3(0.27, 0.18, 0.42)) * edge;
                float t=mod(time,9.);
                if (raid) {
                    rgb += .12 * accent * activeTime(t,4.2) * (edge + .3);
                } else if (time < 18.) {
                    vec3 jaw = vec3(8.7,time < 9. ? 6.35 : 14.7,0.);
                    rgb += vec3(1.,.34,.056) * exp(-length(world-jaw)*.62) * activeTime(t,time<9.?4.2:5.3);
                }
            }
            color = vec4(rgb * tint, translucent ? texel.a : 1.0);
            // The addon's relief mesh uses inverse distance from the same
            // projection as the colour pass. Keep clear pixels at infinity.
            if (bakeDepth) {
                vec2 pos=(gl_FragCoord.xy-vec2(512.,256.))/vec2(426.,214.);
                color.rgb*=.85-.24*smoothstep(.35,1.18,length(pos));
                color.a=clamp(.5*distanceScale*gl_FragCoord.w,0.,1.);
            }
        }`;

    function unpack(encoded, Type) {
        const bytes = Uint8Array.from(atob(encoded), ch => ch.charCodeAt(0));
        if (Type.BYTES_PER_ELEMENT === 1) return new Type(bytes.buffer);
        const view = new DataView(bytes.buffer);
        const values = new Type(bytes.length / 2);
        // Signed UVs and positions, unsigned triangle indices, all little endian.
        for (let i = 0; i < values.length; ++i) values[i] = view.getUint16(i * 2, true);
        return values;
    }

    function positions({ p, q }) {
        return Float32Array.from(unpack(p, Int16Array), (value, i) => value * q[i % 3] + q[3 + i % 3]);
    }

    const names = [...new Set(data.m.flatMap(m => m.t2 ? [m.t, m.t2] : [m.t]))];
    const images = await Promise.all(names.map(async name => {
        if (!textures[name]) throw new Error("Missing lair texture: " + name);
        const image = new Image();
        image.src = textures[name];
        await image.decode();
        return image;
    }));

    const program = gl.createProgram();
    const vao = gl.createVertexArray();
    const buffers = [];
    const maps = new Map();

    function dispose() {
        for (const texture of maps.values()) gl.deleteTexture(texture);
        for (const buffer of buffers) gl.deleteBuffer(buffer);
        gl.deleteVertexArray(vao);
        gl.deleteProgram(program);
    }

    function attach(type, source) {
        const shader = gl.createShader(type);
        gl.shaderSource(shader, source);
        gl.compileShader(shader);
        gl.attachShader(program, shader);
        gl.deleteShader(shader);
        if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
    }

    function upload(target, values) {
        const buffer = gl.createBuffer();
        buffers.push(buffer);
        gl.bindBuffer(target, buffer);
        gl.bufferData(target, values, gl.STATIC_DRAW);
        return buffer;
    }

    function attribute(index, count, type, values) {
        if (values) upload(gl.ARRAY_BUFFER, values);
        gl.enableVertexAttribArray(index);
        gl.vertexAttribPointer(index, count, type, type !== gl.FLOAT && type !== gl.SHORT, 0, 0);
    }

    try {
        attach(gl.VERTEX_SHADER, vertex);
        attach(gl.FRAGMENT_SHADER, fragment);
        gl.linkProgram(program);
        if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
        const uniforms = {};
        for (const name of ["model", "vp", "pose", "eye", "tint", "cave", "cutout", "diffuse", "fissure", "time",
                            "dual", "detail", "translucent", "bakeDepth", "raid", "env", "accent", "fog", "spots[0]",
                            "direction", "mode", "count", "distanceScale", "floorY"]) {
            uniforms[name] = gl.getUniformLocation(program, name);
        }

        gl.bindVertexArray(vao);
        // Static meshes use each base buffer at both attribute locations.
        attribute(0, 3, gl.FLOAT, positions(data));
        attribute(2, 3, gl.FLOAT, alt && alt !== data && positions(alt));
        // The supplied Amethrax crystal has no normal buffer.
        if (data.n) {
            attribute(1, 3, gl.BYTE, unpack(data.n, Int8Array));
            attribute(3, 3, gl.BYTE, alt && alt !== data && unpack(alt.n, Int8Array));
        }
        attribute(4, 2, gl.SHORT, unpack(data.u, Int16Array));
        if (data.c) attribute(5, 3, gl.UNSIGNED_BYTE, unpack(data.c, Uint8Array));
        if (data.u2) attribute(6, 2, gl.SHORT, unpack(data.u2, Int16Array));
        if (data.w) attribute(7, 1, gl.UNSIGNED_BYTE, unpack(data.w, Uint8Array));

        const groups = data.m.map(material => {
            const indices = unpack(material.i, Uint16Array);
            const buffer = upload(gl.ELEMENT_ARRAY_BUFFER, indices);
            return { material, buffer, count: indices.length };
        });
        gl.bindVertexArray(null);
        gl.bindBuffer(gl.ARRAY_BUFFER, null);

        gl.activeTexture(gl.TEXTURE0);
        gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
        gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
        images.forEach((image, i) => {
            const texture = gl.createTexture();
            maps.set(names[i], texture);
            gl.bindTexture(gl.TEXTURE_2D, texture);
            gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.REPEAT);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
            gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
            gl.generateMipmap(gl.TEXTURE_2D);
        });

        function draw(mix, transform, vp, tint, eye, time, fx) {
            gl.enable(gl.DEPTH_TEST);
            gl.depthMask(true);
            gl.disable(gl.CULL_FACE);
            gl.disable(gl.BLEND);
            gl.useProgram(program);
            gl.bindVertexArray(vao);
            gl.uniformMatrix4fv(uniforms.model, false, transform);
            gl.uniformMatrix4fv(uniforms.vp, false, vp);
            gl.uniform1f(uniforms.pose, Math.min(1, Math.max(0, mix)));
            gl.uniform3fv(uniforms.eye, eye);
            gl.uniform3fv(uniforms.tint, tint);
            gl.uniform1i(uniforms.cave, data.c ? 1 : 0);
            gl.uniform1f(uniforms.time, time);
            gl.uniform1i(uniforms.diffuse, 0);
            gl.uniform1i(uniforms.detail, 1);
            gl.uniform1i(uniforms.raid, fx ? 1 : 0);
            gl.uniform1i(uniforms.bakeDepth, fx?.bakeDepth ? 1 : 0);
            if (fx) {
                gl.uniform1i(uniforms.env, fx.env ? 1 : 0);
                gl.uniform3fv(uniforms.accent, fx.color);
                gl.uniform3fv(uniforms.fog, fx.fog);
                if (fx.spots.length) gl.uniform4fv(uniforms["spots[0]"], fx.spots);
                gl.uniform2fv(uniforms.direction, fx.direction);
                gl.uniform1f(uniforms.distanceScale, fx.distance);
                gl.uniform1f(uniforms.floorY, fx.floor);
                gl.uniform1i(uniforms.count, fx.spots.length/4);
                gl.uniform1i(uniforms.mode, fx.mode);
            }
            gl.activeTexture(gl.TEXTURE0);
            for (const { material, buffer, count } of groups) {
                gl.uniform1i(uniforms.cutout, material.b === 1 ? 1 : 0);
                const blend = material.b === 2 && !fx?.bakeDepth;
                gl.uniform1i(uniforms.translucent, blend ? 1 : 0);
                if (blend) {
                    gl.enable(gl.BLEND);
                    gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);
                } else gl.disable(gl.BLEND);
                gl.depthMask(!blend);
                gl.uniform1i(uniforms.dual, material.t2 ? 1 : 0);
                gl.activeTexture(gl.TEXTURE1);
                gl.bindTexture(gl.TEXTURE_2D, maps.get(material.t2 || material.t));
                gl.activeTexture(gl.TEXTURE0);
                gl.uniform1i(uniforms.fissure, material.t === "wmo_128581.jpg" ? 1 : 0);
                gl.bindTexture(gl.TEXTURE_2D, maps.get(material.t));
                gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, buffer);
                gl.drawElements(gl.TRIANGLES, count, gl.UNSIGNED_SHORT, 0);
            }
            gl.bindVertexArray(null);
            gl.depthMask(true);
            gl.disable(gl.BLEND);
        }
        return { draw, dispose };
    } catch (error) {
        dispose();
        throw error;
    }
}
