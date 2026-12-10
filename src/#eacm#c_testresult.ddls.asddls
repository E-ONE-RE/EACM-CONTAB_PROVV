@AccessControl.authorizationCheck: #CHECK
@EndUserText.label: 'Esiti test MTE/MDE/FIRR/FISC'
@Metadata.ignorePropagatedAnnotations: true
@UI.headerInfo: { typeName: 'Esito test', typeNamePlural: 'Esiti test',
  title: { type: #STANDARD, value: 'ProcessType' },
  description: { type: #STANDARD, value: 'Agent' } }
@UI.presentationVariant: [{ sortOrder: [
  { by: 'ResultTimestamp', direction: #DESC },
  { by: 'ProcessType', direction: #ASC },
  { by: 'RequestUUID', direction: #ASC },
  { by: 'MessageNo', direction: #ASC },
  { by: 'PartNo', direction: #ASC }
] }]
define root view entity /EACM/C_TESTRESULT
  as select from /eacm/test_msg as Message
    left outer join /eacm/test_job as Job
      on  Job.process_type = Message.process_type
      and Job.request_uuid = Message.request_uuid
    left outer join /eacm/async_req as Request
      on  Request.process_id = Message.process_type
      and Request.request_uuid = Message.request_uuid
      and Request.operation = 'POST'
      and Request.preview = 'X'
    left outer join /eacm/async_par as RequestParam
      on RequestParam.request_uuid = Request.request_uuid
{
  @UI.facet: [{
    id: 'ResultDetails', purpose: #STANDARD, type: #IDENTIFICATION_REFERENCE,
    label: 'Dettaglio esito test', position: 10
  }]
  @EndUserText.label: 'Tipo test'
  @UI.identification: [{ position: 10 }]
  @UI.lineItem: [{ position: 30 }]
  @UI.selectionField: [{ position: 10 }]
  key Message.process_type as ProcessType,

  @UI.hidden: true
  key Message.request_uuid as RequestUUID,
  @UI.hidden: true
  key Message.message_no as MessageNo,
  @UI.hidden: true
  key Message.part_no as PartNo,

  @EndUserText.label: 'Data esecuzione'
  @UI.identification: [{ position: 20 }]
  @UI.lineItem: [{ position: 10 }]
  @UI.selectionField: [{ position: 20 }]
  tstmp_to_dats(
    cast( floor( coalesce( Job.changed_at, Request.changed_at ) ) as abap.dec(15,0) ),
    abap_user_timezone( $session.user, $session.client, 'NULL' ),
    $session.client, 'NULL'
  ) as ExecutionDate,

  @EndUserText.label: 'Ora esecuzione'
  @UI.identification: [{ position: 30 }]
  @UI.lineItem: [{ position: 20 }]
  tstmp_to_tims(
    cast( floor( coalesce( Job.changed_at, Request.changed_at ) ) as abap.dec(15,0) ),
    abap_user_timezone( $session.user, $session.client, 'NULL' ),
    $session.client, 'NULL'
  ) as ExecutionTime,

  @EndUserText.label: 'Agente'
  @UI.identification: [{ position: 40 }]
  @UI.lineItem: [{ position: 40 }]
  @UI.selectionField: [{ position: 40 }]
  Message.agent as Agent,

  @EndUserText.label: 'Importo'
  @UI.identification: [{ position: 50 }]
  @Semantics.amount.currencyCode: 'Currency'
  @UI.lineItem: [{ position: 50 }]
  Message.amount as Amount,

  @EndUserText.label: 'Valuta'
  @UI.identification: [{ position: 60 }]
  Message.currency as Currency,

  @EndUserText.label: 'Numero righe'
  @UI.identification: [{ position: 70 }]
  @UI.lineItem: [{ position: 60 }]
  Message.source_count as SourceCount,

  @EndUserText.label: 'Messaggio'
  @UI.identification: [{ position: 80 }]
  @UI.lineItem: [{ position: 70 }]
  @UI.multiLineText: true
  Message.message_text as MessageText,

  @EndUserText.label: 'Errore'
  @UI.identification: [{ position: 90 }]
  @UI.lineItem: [{ position: 80 }]
  @UI.selectionField: [{ position: 30 }]
  cast( case Message.message_type
    when 'E' then 'X' when 'A' then 'X' when 'X' then 'X'
    else '' end as abap_boolean ) as HasError,

  @UI.hidden: true
  coalesce( Job.changed_at, Request.changed_at ) as ResultTimestamp,
  @UI.hidden: true
  coalesce( Job.bukrs, RequestParam.bukrs ) as CompanyCode
}
where
     ( ( Message.process_type = 'MTE' or Message.process_type = 'MDE' )
       and Job.request_uuid is not null )
  or ( ( Message.process_type = 'FIRR' or Message.process_type = 'FISC' )
       and Request.request_uuid is not null
       and RequestParam.request_uuid is not null )
