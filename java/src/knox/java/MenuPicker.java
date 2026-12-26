package knox.java;

import java.io.*;
import java.nio.file.Path;
import javax.swing.*;
import javax.swing.filechooser.FileNameExtensionFilter;
import javax.swing.filechooser.FileSystemView;

/** PZ starts with java.awt.headless=true. Only the dialog runs separately,
 * using the bundled runtime and this jar. Never change the game JVM flags. */
public final class MenuPicker {
    static synchronized String ask(String kind, String title) throws Exception {
        File jar = new File(MenuPicker.class.getProtectionDomain().getCodeSource().getLocation().toURI());
        String exe = File.separatorChar == '\\' ? "javaw.exe" : "java";
        String java = Path.of(System.getProperty("java.home"), "bin", exe).toString();
        ProcessBuilder builder = new ProcessBuilder(java, "-Djava.awt.headless=false",
            "-cp", jar.getAbsolutePath(), MenuPicker.class.getName(), kind);
        builder.redirectError(ProcessBuilder.Redirect.DISCARD);
        Process process = builder.start();
        try {
            try (DataOutputStream out = new DataOutputStream(process.getOutputStream())) { out.writeUTF(title); }
            try (DataInputStream in = new DataInputStream(process.getInputStream())) { return in.readUTF(); }
        } finally { process.destroy(); }
    }

    private static String select(String kind, String title) throws Exception {
        UIManager.setLookAndFeel(UIManager.getSystemLookAndFeelClassName());
        boolean music = "music".equals(kind);
        if ("dlss".equals(kind)) {
            String[] labels = title.split("\\|", -1);
            if (labels.length != 4) throw new IllegalArgumentException();
            JOptionPane pane = new JOptionPane(labels[0] + "\n\nKnoxNGX.dll · github.com/SVNTHETIK\n"
                + "nvngx_dlss.dll · github.com/NVIDIA\n%LOCALAPPDATA%\\KnoxInventory\\ngx2",
                JOptionPane.QUESTION_MESSAGE, JOptionPane.DEFAULT_OPTION, null,
                new Object[]{labels[1], labels[2], labels[3]}, labels[1]);
            JDialog dialog = pane.createDialog("Knox  /  DLSS + DLAA");
            dialog.setAlwaysOnTop(true);
            try { dialog.setVisible(true); } finally { dialog.dispose(); }
            if (labels[1].equals(pane.getValue())) return "download";
            if (!labels[2].equals(pane.getValue())) return "";
        }
        JFileChooser picker = new JFileChooser(FileSystemView.getFileSystemView().getHomeDirectory()) {
            protected JDialog createDialog(java.awt.Component parent) {
                JDialog d = super.createDialog(parent);
                d.setAlwaysOnTop(true);
                return d;
            }
        };
        if (music) {
            picker.setDialogTitle(title);
            picker.setFileSelectionMode(JFileChooser.DIRECTORIES_ONLY);
            picker.setAcceptAllFileFilterUsed(false);
        } else {
            picker.setFileFilter(new FileNameExtensionFilter("Knox DLSS (.zip) / KnoxNGX.dll", "zip", "dll"));
        }
        if ("probe".equals(kind)) return picker.getCurrentDirectory().getAbsolutePath() + "|" + title;
        int choice = picker.showOpenDialog(null);
        if (choice == JFileChooser.ERROR_OPTION) throw new IOException("Dialog unavailable");
        return choice == JFileChooser.APPROVE_OPTION ? picker.getSelectedFile().getAbsolutePath() : "";
    }

    public static void main(String[] args) throws Exception {
        String title = new DataInputStream(System.in).readUTF();
        String[] answer = new String[1];
        SwingUtilities.invokeAndWait(() -> {
            try { answer[0] = select(args[0], title); }
            catch (Exception e) { throw new IllegalStateException(e); }
        });
        try (DataOutputStream out = new DataOutputStream(new FileOutputStream(FileDescriptor.out))) {
            out.writeUTF(answer[0]);
        }
    }
}
