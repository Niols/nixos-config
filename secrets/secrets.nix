let
  inherit (builtins) attrValues foldl' mapAttrs;
  ## `mergeAttrs` and `concatMapAttrs` are in `lib.trivial` and `lib.attrsets`,
  ## but we would rather avoid a dependency in nixpkgs for this file.
  mergeAttrs = x: y: x // y;
  concatMapAttrs = f: v: foldl' mergeAttrs { } (attrValues (mapAttrs f v));

  machines = import ../machines.nix;
in

concatMapAttrs
  (name: machines: {
    "${name}.age".publicKeys = [
      ## a backup key injected in all secrets
      "age1pq1yjasxtaqz4842q4u7jqja2exzttrazhqw4f9skhqkxrjg6ax9yyv6ut4xu9qdt9ga3zjepxwahjvxjj4r66hczga2kgamafpw3jreadurx65znnj5f6kyq7wr34j00fmdw784384zuy56y324fsx7dhxq407px2f2gu8t6xxxrnnc09fszgy9guez3yt95razpacjne85yyv3res7dyvc8zk9pkzmdjz9ft849xkrgusa6kwwlg3rz0enmrthyu4lgyuy69m7wdj90e322qyzxy7wkrz637t8tvzjp2j8n2ztgc5xq5veq3847mz9duvt5jnpprge88kmuqsf8fgrem90q8ndx04rf0p85xy9fuxv4lnhg27dvqyq30f2dzpq3jjqenjgqnrexv24quc3xgtzlkpnq38k792dwcq6xrgxj4mzuv2vpskc4v6v488jjwfv4gksuetp9yp5jqsdwwc8wyrdjjqdqdcw9wmhdydqcufgyhg8dttshvsjjcckpzqq7ggzxzw8738r2enlmjqrjd65wwnx78a8jyj6pd2nvv3z5zv3rk2xe4afz4c3w2twts3wuc2w5jrmsluds99yrse4xx6nzw25kpftyl74kfwx4vxdz8fkev3c4ctgv0zwt9970fexk3fny02gnzl8px9qzfuugtmnxpjnj743z2pttprrwnlzksueglk4uhekq9z79lfxx3j35duwyhskthlypyekdm2vkzmp59fyt5vq26nrt89vxqqzkgfseq6t0k4yceygwgew9jnv7d8cld84xm9jnxyq8u3996236cdadrjplhrgc9d3rhcf95fszkq6pjk59mz2d0d8vp68w4zlp6dq269g45fz0znz6rmu2kd6ydhvd556jhuhesjgcxdfpz3d3uqhd496c2nprw54xvfx89nt458jankqaae8dfa8s30g5dlrwg4mpm2aayt0htvca6w436sgkyjfuzvg2kr5pwn8svzxzuy3z970cr38yvzjmeyjtp7s52kkka5hev6pgmv5vwg5j0ctzzk8qtz5sfx67m5s7twcfv6y5f4ysuvaqjyjmzjdyfc3w0vmd0m8ky96q4j4y73gj2v49kr6udw9mrfrq6ckqdnwvaeyxsx4jc02k4sslfqu2gs8uqmy40wfd98p3fzamxtgvamqgxdefvp5vt2tpyyjk35p3rhpyrcc9rgxd4jg6u4crue4j6gnuyj5d5nqgrnfj4ztauzhwlcqtvu2ekdu2yz7v264kvrsqxr345ch9zcx66mfcna20g6lfnhnd3yzrjnf9ze94g7njkqg5cq3zfyh9xc6hyhtjjnn9yc7zx4sf0wvys6mfh0j77vahwt9asu2kgl0p5lqpn4tnrlhsdpxfxpzvnvt85vr3r5tja2nrvpe079pvcqyng7qxmvuv69zdqk25v9e9ayku37l2hy6evvmzdydum2vppkvlw6m3ujh4jtd4q5pcs9qwty57rh2jv6wvtfz6su3l89dgp3dw6xl27duqqrgakru5cgk5gv2k4t76lwff5l985y84ccdwk7kkc5w97dcjue3zcczk748lq3jtqcgyf4vx6pv94ft5aj0vdsftqcdfcdclzjn2f2dtqff0vpzucyw68e29m2us3hl8atj94ze28v9wra5zsccacuz7e33hmpj68qdjeyd3daaen8y6e9qm672u3lgxdf0mz942jjl4pu0tpd55592486t5n644y2cqw5w483vexgx5z4muvwmpmv4ysxgjnff34xyau9dczrdl78r8ke38j898cqgfz68xuwcjxfc5muga90z7egjkfxty7u8lx0pyd76ej2lyl5yya3gwxhl8metu9jda2vmjxsa6a6c4z6esl660c9xzlmpcahzqnngs4vqgj36mafyt9g2jv7war63lwqyclsjkq9"
    ]
    ++ map (machine: machine.ageKey) machines;
  })

  (
    with machines.all;
    with machines.homes;

    {
      ############################################################################
      ## Files and their host keys

      atticd-environment = [ anastasia ];
      attic-client-config = [
        ahlaya-niols
        ahlaya-work
        gromit-niols
      ];

      bind-key-anastasia-ddns = [
        anastasia
        helga
        orianne
      ];

      dancelor-github-token = [ orianne ];

      grafana-secret-key = [ orianne ];

      ## NOTE: The following passwords need to be hashed in an encrypted form,
      ## which can be done with the `mkpasswd` command.
      password-ahlaya-niols = [ ahlaya ];
      password-ahlaya-root = [ ahlaya ];
      password-anastasia-niols = [ anastasia ];
      password-anastasia-root = [ anastasia ];
      password-ahlaya-work = [ ahlaya ];
      password-gromit-niols = [ gromit ];
      password-gromit-root = [ gromit ];
      password-helga-niols = [ helga ];
      password-helga-root = [ helga ];
      password-orianne-root = [ orianne ];

      syncthing-server-passwd = [ anastasia ];
      syncthing-server-cert = [ anastasia ];
      syncthing-server-key = [ anastasia ];
      syncthing-ahlaya-cert = [ ahlaya ];
      syncthing-ahlaya-key = [ ahlaya ];
      syncthing-gromit-cert = [ gromit ];
      syncthing-gromit-key = [ gromit ];

      hester-atticd-backup-repokey = [ anastasia ];
      hester-atticd-backup-identity = [ anastasia ];
      hester-dancelor-backup-repokey = [ orianne ];
      hester-dancelor-backup-identity = [ orianne ];
      hester-samba-credentials = [
        anastasia
        helga
        orianne
        ahlaya
        gromit
      ];
      hester-git-backup-repokey = [ anastasia ];
      hester-git-backup-identity = [ anastasia ];
      hester-grafana-backup-repokey = [ orianne ];
      hester-grafana-backup-identity = [ orianne ];
      hester-jellyfin-backup-repokey = [ anastasia ];
      hester-jellyfin-backup-identity = [ anastasia ];
      hester-matrix-backup-repokey = [ helga ];
      hester-matrix-backup-identity = [ helga ];
      hester-niolscloud-backup-repokey = [ anastasia ];
      hester-niolscloud-backup-identity = [ anastasia ];
      hester-syncthing-backup-repokey = [ anastasia ];
      hester-syncthing-backup-identity = [ anastasia ];
      hester-teamspeak-backup-repokey = [ helga ];
      hester-teamspeak-backup-identity = [ helga ];
      hester-web-backup-repokey = [ helga ];
      hester-web-backup-identity = [ helga ];

      ftp-password-kerl = [ anastasia ];

      no-reply-smtp-password = [ orianne ];

      matrix-synapse-signing-key = [ helga ];
      matrix-synapse-macaroon-secret = [ helga ];
      matrix-synapse-registration-secret = [ helga ];

      mosquitto-password-nrg_dongle_pro = [ orianne ];
      mosquitto-password-telegraf = [ orianne ];
      telegraf-secrets = [ orianne ];

      nebula-mesh-ca-crt = [
        ahlaya
        anastasia
        gromit
        helga
        orianne
      ];
      nebula-mesh-ahlaya-crt = [ ahlaya ];
      nebula-mesh-ahlaya-key = [ ahlaya ];
      nebula-mesh-anastasia-crt = [ anastasia ];
      nebula-mesh-anastasia-key = [ anastasia ];
      nebula-mesh-gromit-crt = [ gromit ];
      nebula-mesh-gromit-key = [ gromit ];
      nebula-mesh-helga-crt = [ helga ];
      nebula-mesh-helga-key = [ helga ];
      nebula-mesh-orianne-crt = [ orianne ];
      nebula-mesh-orianne-key = [ orianne ];

      netrc-niols = [
        ahlaya-niols
        ahlaya-work
        gromit-niols
      ];
      netrc-work = [
        headless-work
      ];

      niolscloud-exporter-token = [ orianne ]; # for the monitoring machine, not the cloud machine
      niolscloud-secrets = [ anastasia ];

      ## Read-only authentication to substituters. This is distributed widely
      ## and should not contain sensitive tokens. See `attic-client-config` for
      ## write- or godlike- powers.
      nix-client-netrc = [
        ahlaya
        anastasia
        gromit
        helga
        orianne
        # homes:
        ahlaya-niols
        ahlaya-work
        gromit-niols
        headless-work
      ];

      octodns-cloudflare-token = [ orianne ];
      ddclient-cloudflare-token = [ anastasia ];

      probo-enrollment-token = [ ahlaya ];

      rclone-gdrive-client-id = [
        ahlaya-niols
        gromit-niols
      ];
      rclone-gdrive-client-secret = [
        ahlaya-niols
        gromit-niols
      ];
      rclone-gdrive-token = [
        ahlaya-niols
        gromit-niols
      ];

      postgresql-password-grafana = [
        anastasia
        helga
        orianne
      ];

      rutorrent-passwd = [ orianne ];

      wireguard-ahlaya-ahrefs-key = [ ahlaya ];
    }
  )
