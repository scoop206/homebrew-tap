class Frame < Formula
  desc "Worktree workspaces for Claude Code, run inside Neovim"
  homepage "https://github.com/scoop206/frame"
  url "https://github.com/scoop206/frame/archive/ef1622accccc6e25f7ac28a055f41af4bf155b32.tar.gz"
  version "0.2.0"
  sha256 "1c389b9a1cdde1097de6fb8dcb1197e2661f2d42c5a021e3168432857defe51f"
  license "MIT"

  livecheck do
    url :stable
    strategy :github_latest
  end

  # Users bring their own Neovim; see caveats.
  depends_on "neovim" => :test

  uses_from_macos "jq", since: :sequoia
  uses_from_macos "lsof"
  uses_from_macos "perl"
  uses_from_macos "zsh"

  def install
    # LICENSE and README.md stay behind for brew, which puts them in the keg.
    libexec.install Dir["*"] - %w[LICENSE README.md]
    # A source archive has no .git for `frame --version` to describe.
    (libexec/"VERSION").write "v#{version}\n"
    bin.install_symlink libexec/"bin/frame"
  end

  def caveats
    s = <<~EOS
      frame needs two things this formula doesn't install, both on your PATH:
        Neovim 0.10 or newer, as `nvim`. Use your own; if you have none: brew install neovim
        Claude Code, as `claude`: https://claude.com/claude-code

      Optional:
        fzf, a nicer picker for `frame shell --find` and `--recent`
        Docker with the compose plugin, for `frame services`
    EOS
    if OS.mac?
      s += <<~EOS.gsub(/^/, "  ")
        Ghostty, for `frame focus`, `frame spawn` and click-to-focus banners
        terminal-notifier, for banners with frame's icon:
          brew install terminal-notifier
          frame notifications init
      EOS
    end
    s + <<~EOS

      Your buffers, services and settings go in ~/.config/frame:
        https://github.com/scoop206/frame#customizing-frame
      Don't edit files under #{opt_libexec}: an upgrade replaces them.
    EOS
  end

  test do
    assert_equal "frame v#{version}", shell_output("#{bin}/frame --version").strip
    assert_match "frame wt TOPIC", shell_output("#{bin}/frame --help")

    # Boot a frame for real: a headless nvim that loads the layout. Only its
    # window is faked (it needs a terminal), and so is claude.
    server_pid = testpath/"server.pid"
    (testpath/"stubs/claude").write "#!/bin/sh\nexec cat\n"
    (testpath/"stubs/nvim").write <<~SH
      #!/bin/sh
      [ "$1" = --remote-ui ] && exit 0
      [ "$2" = -S ] && echo $$ > "#{server_pid}"
      exec "#{formula_opt_bin("neovim")}/nvim" "$@"
    SH
    chmod 0755, [testpath/"stubs/claude", testpath/"stubs/nvim"]
    (testpath/"work").mkpath
    ENV.prepend_path "PATH", testpath/"stubs"
    # The test sandbox only allows sockets below testpath.
    ENV["FRAME_RUNDIR"] = testpath/"run"
    ENV["FRAME_STATEDIR"] = testpath/"state"
    ENV["FRAME_HEADLESS"] = "1"
    socket = testpath/"run/shell-brewtest.nvim"
    rpc = "nvim --headless --server #{socket} --remote-expr"

    begin
      system bin/"frame", "shell", "-C", testpath/"work", "brewtest"
      assert_path_exists socket

      # The session must hold the opt path: the Cellar one goes away on upgrade.
      root = shell_output("#{rpc} '$FRAME_ROOT' 2>&1").strip
      assert_match %r{/opt/frame/libexec$}, root
      assert_equal libexec.realpath, Pathname(root).realpath
      # The layout's last step opens the buffers, so it ran to the end.
      assert_equal "1", shell_output("#{rpc} 'bufexists(\"claude\")' 2>&1").strip
      assert_match "brewtest", shell_output("#{bin}/frame ls")

      system bin/"frame", "stop", "-f", "shell/brewtest"
      refute_path_exists socket
    ensure
      # The server has its own session, so nothing else would end it.
      quiet_system "kill", server_pid.read.strip if server_pid.exist?
    end
  end
end
