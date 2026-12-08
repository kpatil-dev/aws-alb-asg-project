locals {
  subnets = {
    public_subnet1 = {
      netnum      = 1
      az_index    = 0
      is_public   = true
      subnet_name = "Public_subnet1"
    }

    public_subnet2 = {
      netnum      = 2
      az_index    = 1
      is_public   = true
      subnet_name = "Public_subnet2"
    }

    private_subnet1 = {
      netnum      = 11
      az_index    = 0
      is_public   = false
      subnet_name = "private_subnet1"
    }

    private_subnet2 = {
      netnum      = 12
      az_index    = 1
      is_public   = false
      subnet_name = "private_subnet2"
    }
  }
}


locals {
  nat_gateways = {
    nat1 = {
      public_subnet_key = "public_subnet1"
      nat_name          = "gw NAT1"
    }

    nat2 = {
      public_subnet_key = "public_subnet2"
      nat_name          = "gw NAT2"
    }
  }
}

locals {
  private_route_tables = {
    private_rt1 = {
      nat_gateway_key = "nat1"
      subnet_key      = "private_subnet1"
    }

    private_rt2 = {
      nat_gateway_key = "nat2"
      subnet_key      = "private_subnet2"
    }
  }
}




locals {
  ec2_instances = {
    server1 = {
      subnet_key   = "private_subnet1"
      server_name  = "private-ec2-1"
      page_content = "Response from server 1"
    }
    server2 = {
      subnet_key   = "private_subnet2"
      server_name  = "private-ec2-2"
      page_content = "Response from server 2"
    }
  }
}

