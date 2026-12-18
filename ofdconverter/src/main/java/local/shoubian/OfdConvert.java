package local.shoubian;

import org.ofdrw.converter.ConvertHelper;

import java.nio.file.Path;
import java.nio.file.Paths;

public class OfdConvert {
    public static void main(String[] args) throws Exception {
        if (args.length < 3) {
            System.err.println("usage: OfdConvert <toPdf> <input.ofd> <output.pdf>");
            System.exit(2);
        }
        String cmd = args[0];
        Path in = Paths.get(args[1]);
        Path out = Paths.get(args[2]);
        if ("toPdf".equals(cmd) || "toPdfItext".equals(cmd)) {
            ConvertHelper.toPdf(in, out);
            System.out.println("OK " + out.toAbsolutePath());
        } else if ("toPdfPdfBox".equals(cmd)) {
            ConvertHelper.usePDFBox();
            ConvertHelper.toPdf(in, out);
            System.out.println("OK " + out.toAbsolutePath());
        } else {
            System.err.println("unknown command: " + cmd);
            System.exit(2);
        }
    }
}
