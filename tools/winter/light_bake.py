"""Author, 21 Dec 2026. Trace the installed room, never the old study meshes.

The instruments are the author's frozen 15 Dec CPU bakers. The vertex loader,
the 97 placements and the textures come from the target bar. No graphics
context, save, game process or Workshop unpack is needed.
"""
import os
from pathlib import Path
import subprocess


def sources(art):
    probe = (art/'bar_light/ProbeBake.java').read_text(encoding='utf-8-sig')
    # Bind only the artist's own model directories. Neither the old furnishing
    # pack nor the props at the developer's current Workshop paths are inputs.
    first = probe.index('        var paths=harness.getDeclaredMethod(')
    last = probe.index('        KnoxBarFrame room=', first)
    probe = probe[:first] + '        File[] roots={new File(mod,"42"),new File(mod,"common")};\n' + probe[last:]
    probe = probe.replace('if(f.isFile())return f;}return null;});',
                          'if(f.isFile())return f;}return null;},false);')
    yield 'ProbeBake', probe

    # As in the original storm baker, replace the integration stage and keep
    # the scene reader and the deterministic sampling order on each cell.
    deep = probe.replace('ProbeBake', 'DeepBake')
    a = deep.rindex('        void point(')
    b = deep.index('    private void grid(', a)
    transport = (art/'bar_storm/Transport.java.inc').read_text(encoding='utf-8-sig')
    deep = deep[:a] + transport + '\n' + deep[b:]
    deep = deep[:deep.rindex('        tracer.grid(target.resolve("room.bin")')] + '''
        tracer.grid(target.resolve("bounce-room.bin"),61,16,63,-5.98f,.055f,-7.95f,.2f,rays);
        tracer.grid(target.resolve("bounce-counter.bin"),140,24,54,-3.76f,1.105f,.304f,.02f,rays);
        tracer.reflections(target.resolve("reflections.bin"),256);
    }
}
'''
    yield 'DeepBake', deep

    ray = probe.replace('ProbeBake', 'RayBake')
    main = ray[ray.index('    public static void main('):ray.index('        int rays=Integer.parseInt(args[1]);')]
    pack = (art/'bar_rays/TracePack.java.inc').read_text(encoding='utf-8-sig')
    yield 'RayBake', ray[:ray.index('    private void grid(')] + pack + '\n' + main + '''
        Path target=Path.of(args[0]);
        tracer.pack(room,target);
        tracer.links(target);
    }
}
'''


def trace(root, art, jdk, work):
    game = Path(os.environ['ProgramFiles(x86)'])/'Steam/steamapps/common/ProjectZomboid'
    jar = root/'42/media/java/client/KnoxInventoryJava.jar'
    classpath = os.pathsep.join(map(str, (work, jar, game/'projectzomboid.jar', game/'ZombieBuddy.jar')))
    inputs = list((root/'tools/barframe').glob('*.java'))
    for name, source in sources(art):
        path = work/(name+'.java')
        path.write_text(source, encoding='utf-8')
        inputs.append(path)
    subprocess.run([jdk/'javac', '--release', '17', '-encoding', 'UTF-8', '-implicit:none',
                    '-d', work, '-cp', classpath, *inputs], cwd=work, check=True)
    for name, folder, count in (('RayBake', 'rays', 0), ('ProbeBake', 'light', 384), ('DeepBake', 'storm', 160)):
        out = work/('bar_'+folder)
        out.mkdir()
        subprocess.run([jdk/'java', '--sun-misc-unsafe-memory-access=allow',
                        '--enable-native-access=ALL-UNNAMED', '-Djava.library.path='+str(game),
                        '-Dorg.lwjgl.librarypath='+str(game), '-cp', classpath,
                        'knox.java.'+name, out, str(count)], cwd=root, check=True)
