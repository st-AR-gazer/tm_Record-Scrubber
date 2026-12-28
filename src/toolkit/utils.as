namespace _IO {
    namespace File {
        void WriteFile(string _path, const string &in content, bool verbose = false) {
            string path = _path;
            if (verbose) log(
                "Writing to file: " + path,
                LogLevel::Info,
                99,
                "_IO::File::WriteFile"
            );

            if (path.EndsWith("/") || path.EndsWith("\\")) {
                log("Invalid file path: " + path, LogLevel::Error, 107, "_IO::File::WriteFile");
                return;
            }

            if (!IO::FolderExists(Path::GetDirectoryName(path))) {
                IO::CreateFolder(Path::GetDirectoryName(path), true);
            }
            IO::File file;
            file.Open(path, IO::FileMode::Write);
            file.Write(content);
            file.Close();
        }

        string ReadFileToEnd(const string &in path, bool verbose = false) {
            if (verbose) log(
                "Reading file: " + path,
                LogLevel::Info,
                144,
                "_IO::File::ReadFileToEnd"
            );
            if (!IO::FileExists(path)) {
                log("File does not exist: " + path, LogLevel::Error, 151, "_IO::File::ReadFileToEnd");
                return "";
            }

            IO::File file(path, IO::FileMode::Read);
            string content = file.ReadToEnd();
            file.Close();
            return content;
        }
    }
}
