// Generated from works.spec.xdr - Works interface v0.1.0
// DO NOT EDIT. Re-run codegen to update.

import * as __gh_protocol from "@thruputchain/protocol";
import * as __gh_protocol_utils from "@thruputchain/protocol/utils";
import * as __gh_contract_spec from "@thruputchain/contract-spec";
import * as __gh_client_contract from "@thruputchain/client/contract";

const __gh_s = __gh_contract_spec.contractSpecString;

const __gh_entrypoints = {
  Works: {
    v0_1: {
      current: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("563233f5129c4bff")),
      donate: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("9657a5dd38e85136")),
      donatedBy: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("996efee242c3d2ef")),
      initialize: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("b11fb505e8883043")),
      left: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("95bc67af2de86ba8")),
      raised: __gh_protocol.contractEntrypointID(__gh_protocol_utils.fromHex("e70d751022517d78")),
    },
  },
} as const;

export namespace works {

  export namespace v0_1 {

    export namespace implementation {

      export type WorksError = 1n | 2n | 3n | 4n;

      export interface Given extends __gh_client_contract.DecodedContractEvent<
        "Given",
        { "round": bigint },
        { "giver": __gh_protocol.ContractAddress; "amount": bigint }
      > {}

      export interface GivenFilter {
        "round"?: __gh_client_contract.ContractEventFilterValue<bigint>;
      }
    }
  }
}

export namespace Works {

  export namespace v0_1 {

    export type CurrentArgs = void;
    export type CurrentResult = bigint;

    export interface DonateArgs {
      round: bigint;
      amount: bigint;
    }
    export type DonateResult = void;

    export interface DonatedByArgs {
      round: bigint;
      who: __gh_protocol.ContractAddress;
    }
    export type DonatedByResult = bigint;

    export type InitializeArgs = void;
    export type InitializeResult = void;

    export interface LeftArgs {
      round: bigint;
    }
    export type LeftResult = bigint;

    export interface RaisedArgs {
      round: bigint;
    }
    export type RaisedResult = bigint;

    export type DeclaredException =
      {
        kind: "declared";
        name: "WorksError";
        selector: 0xb645cdb2d76ecf8cn;
        value: __gh_codegen.works$v0_1$implementation$WorksError;
      };
    export type Exception = __gh_client_contract.ContractException<DeclaredException>;
  }
}

export const spec: __gh_client_contract.ContractSpec = {
  interfaces: [
    {
      name: __gh_s("Works"),
      vers: __gh_s("0.1.0"),
      throws: [
        { selector: 0xb645cdb2d76ecf8cn, ty: { v: __gh_contract_spec.ContractTypeKind.Named, named: { crate_name: __gh_s("works"), major: __gh_s("0.1"), module_path: __gh_s("works::implementation"), declared: __gh_s("WorksError") } } },
      ],
      methods: [
        {
          name: __gh_s("current"),
          args: [
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("donate"),
          args: [
            { name: __gh_s("round"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
            { name: __gh_s("amount"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Void },
          effect: null,
        },
        {
          name: __gh_s("donated_by"),
          args: [
            { name: __gh_s("round"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
            { name: __gh_s("who"), ty: { v: __gh_contract_spec.ContractTypeKind.Address } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("initialize"),
          args: [
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.Void },
          effect: null,
        },
        {
          name: __gh_s("left"),
          args: [
            { name: __gh_s("round"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
          ],
          return_type: { v: __gh_contract_spec.ContractTypeKind.U64 },
          effect: null,
        },
        {
          name: __gh_s("raised"),
          args: [
            { name: __gh_s("round"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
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
        name: { crate_name: __gh_s("works"), major: __gh_s("0.1"), module_path: __gh_s("works::implementation"), declared: __gh_s("WorksError") },
        variants: [
          { name: __gh_s("UnknownRound"), value: 1n },
          { name: __gh_s("AlreadyReady"), value: 2n },
          { name: __gh_s("ZeroAmount"), value: 3n },
          { name: __gh_s("NotOpen"), value: 4n },
        ],
      },
    },
  ],
  events: [
    {
      name: { crate_name: __gh_s("works"), major: __gh_s("0.1"), module_path: __gh_s("works::implementation"), declared: __gh_s("Given") },
      signature: __gh_protocol.topic(__gh_protocol_utils.fromHex("0a366b26a91c6b93094602fc3da4d2e911f31fb25d0e884ed58e5bab7b83604a")),
      topics: [
        { name: __gh_s("round"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
      ],
      fields: [
        { name: __gh_s("giver"), ty: { v: __gh_contract_spec.ContractTypeKind.Address } },
        { name: __gh_s("amount"), ty: { v: __gh_contract_spec.ContractTypeKind.U64 } },
      ],
    },
  ],
};

const __gh_codecs = __gh_client_contract.createContractCodecContext(spec.type_defs);

export const Works = {
  v0_1: {
    current: __gh_client_contract.defineContractMethod<
      Works.v0_1.CurrentArgs,
      Works.v0_1.CurrentResult,
      Works.v0_1.DeclaredException
    >({
      interfaceName: "Works",
      interfaceVersion: "0.1.0",
      abiName: "current",
      publicName: "current",
      entrypoint: __gh_entrypoints.Works.v0_1.current,
      effect: spec.interfaces[0]!.methods[0]!.effect,
      args: [
      ],
      returnType: spec.interfaces[0]!.methods[0]!.return_type,
      throws: [
        {
          selector: 0xb645cdb2d76ecf8cn,
          name: "WorksError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    donate: __gh_client_contract.defineContractMethod<
      Works.v0_1.DonateArgs,
      Works.v0_1.DonateResult,
      Works.v0_1.DeclaredException
    >({
      interfaceName: "Works",
      interfaceVersion: "0.1.0",
      abiName: "donate",
      publicName: "donate",
      entrypoint: __gh_entrypoints.Works.v0_1.donate,
      effect: spec.interfaces[0]!.methods[1]!.effect,
      args: [
        {
          abiName: "round",
          publicName: "round",
          type: spec.interfaces[0]!.methods[1]!.args[0]!.ty,
        },
        {
          abiName: "amount",
          publicName: "amount",
          type: spec.interfaces[0]!.methods[1]!.args[1]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[1]!.return_type,
      throws: [
        {
          selector: 0xb645cdb2d76ecf8cn,
          name: "WorksError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    donatedBy: __gh_client_contract.defineContractMethod<
      Works.v0_1.DonatedByArgs,
      Works.v0_1.DonatedByResult,
      Works.v0_1.DeclaredException
    >({
      interfaceName: "Works",
      interfaceVersion: "0.1.0",
      abiName: "donated_by",
      publicName: "donatedBy",
      entrypoint: __gh_entrypoints.Works.v0_1.donatedBy,
      effect: spec.interfaces[0]!.methods[2]!.effect,
      args: [
        {
          abiName: "round",
          publicName: "round",
          type: spec.interfaces[0]!.methods[2]!.args[0]!.ty,
        },
        {
          abiName: "who",
          publicName: "who",
          type: spec.interfaces[0]!.methods[2]!.args[1]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[2]!.return_type,
      throws: [
        {
          selector: 0xb645cdb2d76ecf8cn,
          name: "WorksError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    initialize: __gh_client_contract.defineContractMethod<
      Works.v0_1.InitializeArgs,
      Works.v0_1.InitializeResult,
      Works.v0_1.DeclaredException
    >({
      interfaceName: "Works",
      interfaceVersion: "0.1.0",
      abiName: "initialize",
      publicName: "initialize",
      entrypoint: __gh_entrypoints.Works.v0_1.initialize,
      effect: spec.interfaces[0]!.methods[3]!.effect,
      args: [
      ],
      returnType: spec.interfaces[0]!.methods[3]!.return_type,
      throws: [
        {
          selector: 0xb645cdb2d76ecf8cn,
          name: "WorksError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    left: __gh_client_contract.defineContractMethod<
      Works.v0_1.LeftArgs,
      Works.v0_1.LeftResult,
      Works.v0_1.DeclaredException
    >({
      interfaceName: "Works",
      interfaceVersion: "0.1.0",
      abiName: "left",
      publicName: "left",
      entrypoint: __gh_entrypoints.Works.v0_1.left,
      effect: spec.interfaces[0]!.methods[4]!.effect,
      args: [
        {
          abiName: "round",
          publicName: "round",
          type: spec.interfaces[0]!.methods[4]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[4]!.return_type,
      throws: [
        {
          selector: 0xb645cdb2d76ecf8cn,
          name: "WorksError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
    raised: __gh_client_contract.defineContractMethod<
      Works.v0_1.RaisedArgs,
      Works.v0_1.RaisedResult,
      Works.v0_1.DeclaredException
    >({
      interfaceName: "Works",
      interfaceVersion: "0.1.0",
      abiName: "raised",
      publicName: "raised",
      entrypoint: __gh_entrypoints.Works.v0_1.raised,
      effect: spec.interfaces[0]!.methods[5]!.effect,
      args: [
        {
          abiName: "round",
          publicName: "round",
          type: spec.interfaces[0]!.methods[5]!.args[0]!.ty,
        },
      ],
      returnType: spec.interfaces[0]!.methods[5]!.return_type,
      throws: [
        {
          selector: 0xb645cdb2d76ecf8cn,
          name: "WorksError",
          type: spec.interfaces[0]!.throws[0]!.ty,
        },
      ],
      codecs: __gh_codecs,
    }),
  },
} as const;

export const works = {
  v0_1: {
    implementation: {
      Given: __gh_client_contract.defineContractEvent<
        "Given",
        works.v0_1.implementation.Given["topics"],
        works.v0_1.implementation.Given["fields"],
        works.v0_1.implementation.GivenFilter
      >({
        name: "Given",
        signature: spec.events[0]!.signature,
        topics: [
          {
            name: "round",
            type: spec.events[0]!.topics[0]!.ty,
            representation: "u64",
          },
        ],
        fields: [
          { name: "giver", type: spec.events[0]!.fields[0]!.ty },
          { name: "amount", type: spec.events[0]!.fields[1]!.ty },
        ],
        codecs: __gh_codecs,
      }),
      WorksError: {
        "UnknownRound": 1n,
        "AlreadyReady": 2n,
        "ZeroAmount": 3n,
        "NotOpen": 4n,
      },
    },
  },
} as const;

export type WorksEvent = works.v0_1.implementation.Given;

export function decodeEvent(__gh_event: { topics: globalThis.Uint8Array[]; data: globalThis.Uint8Array }): WorksEvent | null {
  return works.v0_1.implementation.Given.decode(__gh_event);
}

// The types the namespaces above refer to, under names no declaration can capture.
export namespace __gh_codegen {
  export type works$v0_1$implementation$WorksError = works.v0_1.implementation.WorksError;
}
