config {
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "all"
}

# Small, single-purpose stacks: main.tf / variables.tf / outputs.tf is enough
rule "terraform_standard_module_structure" {
  enabled = false
}
