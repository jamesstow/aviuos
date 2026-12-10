# The aviuos shell aliases (modules/system/zsh), as a flat set. Each is a
# default: a user's own alias of the same name, or `unalias`, in ~/.zshrc
# wins.
let
  # The user is Tailscale's operator (modules/system/tailscale): no sudo.
  tailscale = {
    ts = "tailscale";
  };

  general = {
    vim = "nvim";
    r   = "yazi";
    ls  = "eza";
    ll  = "eza -alh";
    c   = "clear";
  };

  git = {
    g   = "git";
    gc  = "git commit";
    gs  = "git status";
    gd  = "git diff";
    gdc = "git diff --cached";
    gpl = "git pull";
    gr  = "git remote";
    grv = "git remote -v";
    gru = "git remote update";
    gpu = "git push";
    ga  = "git add";
    gap = "git add --patch";
    gb  = "git branch";
    gbr = "git branch --remote";
    gco = "git checkout";
    gsp = "git stash pop";
    grs = "git restore --staged";
    grp = "git reset --patch";
  };

  terraform = {
    tf   = "terraform";
    tfa  = "terraform apply";
    tfaa = "terraform apply --auto-approve";
    tfp  = "terraform plan";
    tfi  = "terraform init";
  };

  kubectl = {
    k      = "kubectl";
    ka     = "kubectl apply -f";
    kdl    = "kubectl delete -f";
    kg     = "kubectl get";
    kproxy = "kubectl proxy";
    kpf    = "kubectl port-forward";
    kd     = "kubectl describe";
    kl     = "kubectl logs";
    ke     = "kubectl edit";
    ksec   = "kubectl get secrets";
    kr     = "kubectl api-resources";
    kga    = "kubectl get all";
    kgaa   = "kubectl get all -A";
    kgm    = "kubectl get configmaps";
    kgma   = "kubectl get configmaps -A";
    kgp    = "kubectl get pods";
    kgpa   = "kubectl get pods -A";
    kgs    = "kubectl get services";
    kgsa   = "kubectl get services -A";
    kgc    = "kubectl get certificates";
    kgca   = "kubectl get certificates -A";
    kgi    = "kubectl get ingress";
    kgia   = "kubectl get ingress -A";
    kgd    = "kubectl get deployments";
    kgda   = "kubectl get deployments -A";
    kgn    = "kubectl get nodes";
    kdm    = "kubectl describe configmaps";
    kdp    = "kubectl describe pod";
    kds    = "kubectl describe service";
    kdc    = "kubectl describe certificate";
    kdi    = "kubectl describe ingress";
    kdd    = "kubectl describe deployment";
    kdn    = "kubectl describe nodes";
  };
in
tailscale // general // git // terraform // kubectl
