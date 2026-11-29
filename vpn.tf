######## Azure VPN setup

resource "azurerm_subnet" "gateway" {
  name                 = "GatewaySubnet"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.2.255.0/27"]
}

resource "azurerm_public_ip" "vpn" {
  name                = "azure-vpn-ip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
}

resource "azurerm_virtual_network_gateway" "vpn" {
  name                = "azure-vpn-gw"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  type                = "Vpn"
  vpn_type            = "RouteBased"
  sku                 = "VpnGw1AZ"
  active_active       = false

  ip_configuration {
    name                          = "gw-ip"
    public_ip_address_id          = azurerm_public_ip.vpn.id
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = azurerm_subnet.gateway.id
  }
}

locals {
  aws_tunnel_ips = [
    aws_vpn_connection.azure.tunnel1_address,
    aws_vpn_connection.azure.tunnel2_address,
  ]
  aws_tunnel_psks = [
    aws_vpn_connection.azure.tunnel1_preshared_key,
    aws_vpn_connection.azure.tunnel2_preshared_key,
  ]
}

resource "azurerm_local_network_gateway" "aws" {
  count               = 2
  name                = "aws-lng-${count.index}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  gateway_address     = local.aws_tunnel_ips[count.index]
  address_space       = ["10.1.0.0/16"]
}

resource "azurerm_virtual_network_gateway_connection" "aws" {
  count                      = 2
  name                       = "azure-to-aws-${count.index}"
  location                   = azurerm_resource_group.main.location
  resource_group_name        = azurerm_resource_group.main.name
  type                       = "IPsec"
  virtual_network_gateway_id = azurerm_virtual_network_gateway.vpn.id
  local_network_gateway_id   = azurerm_local_network_gateway.aws[count.index].id
  shared_key                 = local.aws_tunnel_psks[count.index]
}

######## AWS VPN setup

resource "aws_vpn_gateway" "vgw" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "aws-to-azure-vgw" }
}

resource "aws_vpn_gateway_route_propagation" "prop" {
  vpn_gateway_id = aws_vpn_gateway.vgw.id
  route_table_id = aws_route_table.main.id
}

resource "aws_customer_gateway" "azure" {
  bgp_asn    = 65000
  ip_address = azurerm_public_ip.vpn.ip_address
  type       = "ipsec.1"
  tags       = { Name = "azure-cgw" }
}

resource "aws_vpn_connection" "azure" {
  customer_gateway_id = aws_customer_gateway.azure.id
  vpn_gateway_id      = aws_vpn_gateway.vgw.id
  type                = "ipsec.1"
  static_routes_only  = true
  tags                = { Name = "aws-to-azure" }
}

resource "aws_vpn_connection_route" "azure_vnet" {
  vpn_connection_id      = aws_vpn_connection.azure.id
  destination_cidr_block = "10.2.0.0/16"
}

resource "aws_security_group_rule" "icmp_from_azure" {
  type              = "ingress"
  from_port         = -1
  to_port           = -1
  protocol          = "icmp"
  cidr_blocks       = ["10.2.0.0/16"]
  security_group_id = aws_security_group.web.id
}

######## AWS & Azure public ips

output "azure_vpn_public_ip" {
  value = azurerm_public_ip.vpn.ip_address
}

output "aws_tunnel_ips" {
  value = local.aws_tunnel_ips
}