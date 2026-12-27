// Generated from load.spec.xdr - Load interface v0.1.0
// DO NOT EDIT. Re-run codegen to update.

import * as __gh_protocol from "@thruputchain/protocol";
import * as __gh_protocol_utils from "@thruputchain/protocol/utils";
import * as __gh_contract_spec from "@thruputchain/contract-spec";
import * as __gh_client_contract from "@thruputchain/client/contract";

const __gh_s = __gh_contract_spec.contractSpecString;

const __gh_entrypoints = {
  Load: {
    v0_1: {
      give: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("ab7afdb3fda77ba6")),
      givePlain: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("13db8cab54c3f6b3")),
      givenBy: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("ad794f763b548254")),
      initialize: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("250d2cf5188b04a5")),
      left: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("b5f6f0f1eb35e415")),
      plainTotal: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("721837b24c73f246")),
      total: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("468da897abe2095c")),
    },
  },
} as const;

export namespace load {

  export namespace v0_1 {

    export namespace implementation {

      export type LoadError = 1n | 2n;
    }
  }
}

export namespace Load {

  export namespace v0_1 {

    export interface GiveArgs {
      amount: bigint;
    }
    export type GiveResult = void;

    export interface GivePlainArgs {
      amount: bigint;
    }
    export type GivePlainResult = void;

    export interface GivenByArgs {
      who: __gh_protocol.ContractAddress;
    }
    export type GivenByResult = bigint;

    export interface InitializeArgs {
      capacity: bigint;
    }
    export type InitializeResult = void;

    export type LeftArgs = void;
    export type LeftResult = bigint;

    export type PlainTotalArgs = void;
    export type PlainTotalResult = bigint;

    export type TotalArgs = void;
    export type TotalResult = bigint;

    export type DeclaredException =
      {
        kind: "declared";
        name: "LoadError";
        selector: 0x32dedf4d8dc48d3cn;
        value: __gh_codegen.load$v0_1$implementation$LoadError;
      };
    export type Exception = __gh_client_contract.ContractException<DeclaredException>;
  }
}

export const spec: __gh_client_contract.ContractSpec = {
  interfaces: [
    {
      name: __gh_s("Load"),
      vers: __gh_s("0.1.0"),
      throws: [
        { selector: 0x32dedf4d8dc48d3cn, ty: { v: __gh_contract_spec.ContractTypeKind.Named, named: { crate_name: __gh_s("load"), major: __gh_s("0.1"), module_path: __gh_s("load::implementation"), declared: __gh_s("LoadError") } } },
      ],
      methods: [
        {
          name: __gh_s("give"),
          args: [
            { name: __gh_s("amount"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Void },
          effect: null,
        },
        {
          name: __gh_s("give_plain"),
          args: [
            { name: __gh_s("amount"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Void },
          effect: null,
        },
        {
          name: __gh_s("given_by"),
          args: [
            { name: __gh_s("who"), ty: { v: __gh_contract_spec.ContractTypeKind.Address } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("initialize"),
          args: [
            { name: __gh_s("capacity"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Void },
          effect: null,
        },
        {
          name: __gh_s("left"),
          args: [
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("plain_total"),
          args: [
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("total"),
          args: [
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
      ],
    },
  ],
  type_defs: [
    {
      v: __gh_contract_spec.ContractTypeDefKind.TypeDefEnum,
      enum_def: {
        name: { crate_name: __gh_s("load"), major: __gh_s("0.1"), module_path: __gh_s("load::implementation"), declared: __gh_s("LoadError") },
        variants: [
          { name: __gh_s("AlreadyReady"), value: 1n },
          { name: __gh_s("ZeroAmount"), value: 2n },
        ],
      },
    },
  ],
  events: [
  ],
};

const __gh_codecs = __gh_client_contract.createContractCodecContext(spec.type_defs);

export const Load = {
  v0_1: {
    give: __gh_client_contract.defineContractMethod<
      Load.v0_1.GiveArgs,
      Load.v0_1.GiveResult,
      Load.v0_1.DeclaredException
    >({
      interfaceName: "Load",
      interfaceVersion: "0.1.0",
      abiName: "give",
      publicName: "give",
      entrypoint: __gh_entrypoints.Load.v0_1.give,
      effect: spec.interfaces[0]!.methods[0]!.effect,
      args: [
        {
          abiName: "amount",
          publicName: "amount",
          type: spec.interfaces[0]!.methods[0]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[0]!.return_type,
      throws: [
        {
          selector: 0x32dedf4d8dc48d3cn,
          name: "LoadError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    givePlain: __gh_client_contract.defineContractMethod<
      Load.v0_1.GivePlainArgs,
      Load.v0_1.GivePlainResult,
      Load.v0_1.DeclaredException
    >({
      interfaceName: "Load",
      interfaceVersion: "0.1.0",
      abiName: "give_plain",
      publicName: "givePlain",
      entrypoint: __gh_entrypoints.Load.v0_1.givePlain,
      effect: spec.interfaces[0]!.methods[1]!.effect,
      args: [
        {
          abiName: "amount",
          publicName: "amount",
          type: spec.interfaces[0]!.methods[1]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[1]!.return_type,
      throws: [
        {
          selector: 0x32dedf4d8dc48d3cn,
          name: "LoadError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    givenBy: __gh_client_contract.defineContractMethod<
      Load.v0_1.GivenByArgs,
      Load.v0_1.GivenByResult,
      Load.v0_1.DeclaredException
    >({
      interfaceName: "Load",
      interfaceVersion: "0.1.0",
      abiName: "given_by",
      publicName: "givenBy",
      entrypoint: __gh_entrypoints.Load.v0_1.givenBy,
      effect: spec.interfaces[0]!.methods[2]!.effect,
      args: [
        {
          abiName: "who",
          publicName: "who",
          type: spec.interfaces[0]!.methods[2]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[2]!.return_type,
      throws: [
        {
          selector: 0x32dedf4d8dc48d3cn,
          name: "LoadError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    initialize: __gh_client_contract.defineContractMethod<
      Load.v0_1.InitializeArgs,
      Load.v0_1.InitializeResult,
      Load.v0_1.DeclaredException
    >({
      interfaceName: "Load",
      interfaceVersion: "0.1.0",
      abiName: "initialize",
      publicName: "initialize",
      entrypoint: __gh_entrypoints.Load.v0_1.initialize,
      effect: spec.interfaces[0]!.methods[3]!.effect,
      args: [
        {
          abiName: "capacity",
          publicName: "capacity",
          type: spec.interfaces[0]!.methods[3]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[3]!.return_type,
      throws: [
        {
          selector: 0x32dedf4d8dc48d3cn,
          name: "LoadError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    left: __gh_client_contract.defineContractMethod<
      Load.v0_1.LeftArgs,
      Load.v0_1.LeftResult,
      Load.v0_1.DeclaredException
    >({
      interfaceName: "Load",
      interfaceVersion: "0.1.0",
      abiName: "left",
      publicName: "left",
      entrypoint: __gh_entrypoints.Load.v0_1.left,
      effect: spec.interfaces[0]!.methods[4]!.effect,
      args: [
      ],
      returnType: spec.interfaces[0]!.methods[4]!.return_type,
      throws: [
        {
          selector: 0x32dedf4d8dc48d3cn,
          name: "LoadError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    plainTotal: __gh_client_contract.defineContractMethod<
      Load.v0_1.PlainTotalArgs,
      Load.v0_1.PlainTotalResult,
      Load.v0_1.DeclaredException
    >({
      interfaceName: "Load",
      interfaceVersion: "0.1.0",
      abiName: "plain_total",
      publicName: "plainTotal",
      entrypoint: __gh_entrypoints.Load.v0_1.plainTotal,
      effect: spec.interfaces[0]!.methods[5]!.effect,
      args: [
      ],
      returnType: spec.interfaces[0]!.methods[5]!.return_type,
      throws: [
        {
          selector: 0x32dedf4d8dc48d3cn,
          name: "LoadError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    total: __gh_client_contract.defineContractMethod<
      Load.v0_1.TotalArgs,
      Load.v0_1.TotalResult,
      Load.v0_1.DeclaredException
    >({
      interfaceName: "Load",
      interfaceVersion: "0.1.0",
      abiName: "total",
      publicName: "total",
      entrypoint: __gh_entrypoints.Load.v0_1.total,
      effect: spec.interfaces[0]!.methods[6]!.effect,
      args: [
      ],
      returnType: spec.interfaces[0]!.methods[6]!.return_type,
      throws: [
        {
          selector: 0x32dedf4d8dc48d3cn,
          name: "LoadError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
  },
} as const;

export const load = {
  v0_1: {
    implementation: {
      LoadError: {
        "AlreadyReady": 1n,
        "ZeroAmount": 2n,
      },
    },
  },
} as const;

// The types the namespaces above refer to, under names no declaration can capture.
export namespace __gh_codegen {
  export type load$v0_1$implementation$LoadError = load.v0_1.implementation.LoadError;
}
